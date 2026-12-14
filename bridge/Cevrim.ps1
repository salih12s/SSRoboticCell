param([switch]$Test,[switch]$Background)
if(!$Test){throw 'Offline review only'}
Set-Location $PSScriptRoot
. .\Pipe.ps1
Set-StrictMode -Version Latest
$names=@((Import-Csv .\Tags.csv).PLC -replace '\.','_')
function Read-Panel {
 $r=Invoke-M6Pipe $names
 $rows=@($r.Params.Tags)
 if($r.Message -ne 'NotifyReadTag' -or $rows.Count -ne 19 -or (Compare-Object $names $rows.Name)){throw 'Tag list'}
 $h=@{}
 foreach($i in $rows){
  if($i.Quality -ne 'Good' -or $i.QualityCode -ne 192 -or "$($i.ErrorCode)" -ne '0'){throw $i.Name}
  $h[$i.Name.Substring(6)]=[string]$i.Value
 }
 return $h
}
function Wait-Panel {
 $timer=[Diagnostics.Stopwatch]::StartNew()
 $good=0
 while($timer.Elapsed.TotalSeconds -lt 300){
  try {
   $sample=Read-Panel
   $good++
   if($good -ge 5){return $sample}
  }catch{
   if($_.Exception.Message -notmatch 'Timeout|timed out|zaman a[sş]'){throw}
   $good=0
   Report 'WinCC yanit bekleniyor. Komut gonderilmedi.'
  }
  Start-Sleep -Milliseconds 500
 }
 throw 'WinCC not stable'
}
function Write-Panel($fields){
 $batch=@(foreach($k in $fields.Keys){
  if($k -notin 'LinkValid','Heartbeat','CountOK','CountNOK','CellFault','CellReady','CellBusy','CellDone'){throw "Forbidden $k"}
  @{Name="DB_M6_$k";Value=[string]$fields[$k]}
 })
 $r=Invoke-M6Pipe $batch 'WriteTag'
 if($r.Message -ne 'NotifyWriteTag'){throw ($r|ConvertTo-Json -Depth 4)}
 $rows=@($r.Params.Tags)
 if($rows.Count -ne $batch.Count -or (Compare-Object $batch.Name $rows.Name)){throw 'Write ack'}
 foreach($i in $rows){if("$($i.ErrorCode)" -ne '0'){throw "$($i.Name) $($i.ErrorDescription)"}}
}

. "$PSScriptRoot/Alarms.ps1"
function Report($msg){
 $line="$(Get-Date -Format s) $msg"
 $hint=Get-CellAlarm $msg
 if($hint){$line+=" | $hint"}
 Write-Host $line
 Add-Content -LiteralPath $log -Value $line
}
function Is-On($v){
 if("$v" -in '1','TRUE'){return $true}
 if("$v" -in '0','FALSE'){return $false}
 throw 'Bad boolean'
}
function Assert-Start($h,$prev,$armed){
 if(!$armed -or $prev -ne 10 -or $h.StateNo -ne '20' -or !(Is-On $h.StartReq) -or !(Is-On $h.Connected) -or !(Is-On $h.LinkValid) -or (Is-On $h.HmiReset) -or (Is-On $h.Fault) -or $h.Total -ne '0' -or $h.FaultCode -ne '0'){throw 'No fresh PLC Start'}
}
function Frame($phase,$a,$b,$n,$beat){
 foreach($v in $a,$b,$n){if("$v" -notmatch '^\d+$'){throw 'Bad count'}}
 if($a+$b -ne $n -or $n -gt 30){throw 'Count mismatch'}
 if($phase -eq 'Ready' -and $n -ne 0){throw 'Stale lot'}
 if($phase -eq 'Done' -and $n -ne 30){throw 'Partial lot'}
 return @{CountOK=$a;CountNOK=$b;CellReady=[int]($phase -eq 'Ready');CellBusy=[int]($phase -eq 'Run');CellDone=[int]($phase -eq 'Done');CellFault=0;Heartbeat=$beat;LinkValid=1}
}
function Test-LotAck($h,$ok,$nok){
 if($ok+$nok -ne 30 -or $h.StateNo -ne '40' -or $h.FaultCode -ne '0'){return $false}
 return ((Is-On $h.Connected) -and (Is-On $h.Done) -and !(Is-On $h.Fault) -and !(Is-On $h.Busy) -and $h.Total -eq '30' -and $h.CountOK -eq "$ok" -and $h.CountNOK -eq "$nok")
}
function Num($key,$module='PickPlaceControl'){
 $d=$c.Rapid.GetRapidData('T_ROB1',$module,$key)
 try{$v=$d.Value.Value;if($null -eq $v -or "$v" -notmatch '^\d+$'){throw $key};return [int]$v}finally{$d.Dispose()}
}
$script:gripSince=$null
function Check-Grip($code,$running,$moving,$elapsed){
 if($code -eq 0){return}
 if($code -ne 4 -or !$running -or !$moving -or $elapsed -ge 3){throw "ABB gripperFault=$code running=$running moving=$moving elapsed=$elapsed"}
}
function Check-Cell {
 if(!$c.IsVirtual -or $c.SystemId -ne [guid]'00000000-0000-0000-0000-000000000000'){throw 'Only local M5'}
 if("$($c.State)" -ne 'MotorsOn' -or "$($c.OperatingMode)" -ne 'Auto'){throw "ABB $($c.State) $($c.OperatingMode)"}
 $pp=Num ppFault
 if($pp -ne 0){throw "ABB ppFault=$pp"}
 $g=Num gripperFault GripperControl
 if($g -eq 4){
  if(!$script:gripSince){$script:gripSince=[Diagnostics.Stopwatch]::StartNew()}
  $outputs=0
  foreach($key in 'doGripperOpen','doGripperClose'){
   $signal=$c.IOSystem.GetSignal($key)
   try{$outputs+=[int]$signal.Value}finally{$signal.Dispose()}
  }
  $g=Num gripperFault GripperControl
  Check-Grip $g ("$($c.Rapid.ExecutionStatus)" -eq 'Running' -and $phase -in 'Starting','Run') ($outputs -eq 1) $script:gripSince.Elapsed.TotalSeconds
 }
 if($g -eq 0){$script:gripSince=$null}
 elseif($g -ne 4){throw "ABB gripperFault=$g"}
}
function Check-Home {
 Check-Cell
 if("$($c.Rapid.ExecutionStatus)" -ne 'Stopped' -or (Num ppStep) -ne 0){throw 'Not idle'}
 $pos=$c.MotionSystem.ActiveMechanicalUnit.GetPosition([ABB.Robotics.Controllers.MotionDomain.CoordinateSystemType]::World).Trans
 $x=$pos.X-698.489;$y=$pos.Y+51.2579;$z=$pos.Z-768.732
 if(($x*$x+$y*$y+$z*$z) -gt 1){throw "TCP not at Home $pos"}
}
function Check-Initial {
 Check-Home
 foreach($k in 'diPPPickPresent','diGripperOpened','diPPAttached','diGripperClosed','diPPPlacePresent','diCVRunning','diCVEntry','diVisionOK','diVisionNOK','diBinOK','diBinNOK','doPPRefill','doPPAttach','doPPDetach'){
  $sig=$c.IOSystem.GetSignal($k)
  try{
   $want=[int]($k -in 'diPPPickPresent','diGripperOpened')
   if("$($sig.Value)" -ne "$want"){throw "$k=$($sig.Value) expected $want"}
  }finally{$sig.Dispose()}
 }
}
function Check-Supervisor {
 if(!$Background){return}
 $id=[Diagnostics.Process]::GetCurrentProcess().SessionId
 $gate=[Threading.EventWaitHandleAcl]::OpenExisting("Global\SSRoboticCellM6_$id",[System.Security.AccessControl.EventWaitHandleRights]::Synchronize)
 try{if(!$gate.WaitOne(0) -or (Get-Service SSRoboticCellM6).Status -ne 'Running'){throw 'M6 service offline'}}finally{$gate.Dispose()}
}
function Check-Station {
 Check-Supervisor
 $hosts=@(Get-Process Vrchost64)
 if($hosts.Count -ne 1 -or $hosts[0].Id -ne $sessionPid -or $hosts[0].StartTime.Ticks -ne $sessionTime){throw 'Virtual session changed'}
 $station=Join-Path $PSScriptRoot '..\RC1\Station\M6_WinCC.rsstnx'
 # Window titles can briefly disappear while restoring a minimized window.
 for($attempt=0;$attempt -lt 3;$attempt++){
  if(Get-Process RobotStudio | Where-Object {$_.MainWindowTitle -like '*M6_WinCC*'}){break}
  if($attempt -eq 2){throw 'M6_WinCC station not active'}
  Start-Sleep -Milliseconds 100
 }
 try{$stream=[IO.File]::Open($station,'Open','Read','Read');$stream.Dispose()}
 catch [IO.IOException]{if(($_.Exception.GetBaseException().HResult -band 65535) -eq 32){return};throw}
 throw 'M6_WinCC station not open'
}
function Test-StaleLink($row,$beat) {
 if($row.StateNo -ne '90' -or $row.FaultCode -ne '10' -or !(Is-On $row.Fault) -or !(Is-On $row.LinkValid) -or (Is-On $row.Heartbeat) -ne $beat){return $false}
 foreach($k in 'Connected','StartReq','HmiStart','HmiReset','CellBusy','CellDone','CellFault','Busy','Done','Ready'){
  if(Is-On $row[$k]){return $false}
 }
 return ($row.Total -eq '0' -and $row.CountOK -eq '0' -and $row.CountNOK -eq '0')
}
function Assert-ResetPanel($sample,$ok,$nok){
 if($ok+$nok -ne 30 -or (Is-On $sample.StartReq) -or (Is-On $sample.HmiStart) -or (Is-On $sample.Busy) -or (Is-On $sample.CellBusy) -or (Is-On $sample.CellReady) -or (Is-On $sample.CellFault)){throw 'Reset inhibited'}
 $empty=$sample.Total -eq '0' -and $sample.CountOK -eq '0' -and $sample.CountNOK -eq '0'
 if(!$empty -and !($sample.Total -eq '30' -and $sample.CountOK -eq "$ok" -and $sample.CountNOK -eq "$nok")){throw 'Reset counts mismatch'}
 if(!(($sample.StateNo -eq '90' -and $sample.FaultCode -eq '10') -or ($sample.StateNo -eq '40' -and $sample.FaultCode -eq '0') -or ($empty -and $sample.StateNo -eq '0' -and $sample.FaultCode -eq '0'))){throw 'Unexpected reset state'}
}
function Start-Lot {
 if(Test-Path -LiteralPath $pending){throw 'Completed lot - reset only'}
 Check-Station
 Check-Initial
 $m=[ABB.Robotics.Controllers.Mastership]::Request($c.Rapid)
 try{
  $task=$c.Rapid.GetTask('T_ROB1')
  if(!$task.Enabled -or !$task.Motion){throw 'T_ROB1 disabled'}
  $enabled=@($c.Rapid.GetTasks() | Where-Object {$_.Enabled})
  if($enabled.Count -ne 1 -or $enabled[0].Name -ne 'T_ROB1'){throw "Unexpected enabled tasks: $($enabled.Name -join ',')"}
  $task.ResetProgramPointer()
  $p=$task.ProgramPointer
  if($p.Module -ne 'M2Main' -or $p.Routine -ne 'main'){throw "Wrong entry $($p.Module) $($p.Routine)"}
  Check-Initial
  Assert-Start (Read-Panel) 10 $true
  Check-Station
  if($tick.ElapsedMilliseconds -ge 1900){throw 'Start check too slow. New WinCC request required.'}
  [IO.File]::Open($ticket,'CreateNew','Write','None').Dispose()
  $result=$c.Rapid.Start([ABB.Robotics.Controllers.RapidDomain.RegainMode]::Continue,[ABB.Robotics.Controllers.RapidDomain.ExecutionMode]::Continuous,[ABB.Robotics.Controllers.RapidDomain.ExecutionCycle]::Once,[ABB.Robotics.Controllers.RapidDomain.StartCheck]::CallChain,$true)
  if("$result" -ne 'Ok'){throw "Start $result"}
 }finally{$m.Dispose()}
}

$m6Loop={
 $phase='Idle';$prev=-1;$armed=$false;$beat=0;$a=0;$b=0;$n=0;$old='';$clock=[Diagnostics.Stopwatch]::StartNew()
 $active=$true
 $lastWrite=[Diagnostics.Stopwatch]::StartNew()
 $sampleCount=0
 $maxRead=0
 $prevSend=''
 Report "Hazirlik - 90 varsa WinCC RESET. Yalniz 10 durumunda BASLAT."
 while($true){
  $tick=[Diagnostics.Stopwatch]::StartNew()
  if($phase -eq "Idle"){try{$h=Read-Panel}catch{if($_.Exception.Message -eq "Timeout" -and $clock.Elapsed.TotalSeconds -lt 300){Report "Idle timeout - no start";Start-Sleep -Milliseconds 500;continue};throw}}else{$h=Read-Panel}
  $s=[int]$h.StateNo
  $sampleCount++
  $maxRead=[Math]::Max([long]$maxRead,$tick.ElapsedMilliseconds)
  if($sampleCount -eq 100 -or $sampleCount%1000 -eq 0){
   Report "WinCC samples=$sampleCount opens=$m6Opens readRetries=$m6ReadRetries maxReadMs=$maxRead PLC=$s"
  }
  if($phase -eq 'Done' -and $confirmed -and $clock.Elapsed.TotalSeconds -ge $holdSeconds -and (Test-LotAck $h $a $b)){
   $phase='Release';$a=0;$b=0;$n=0;Report 'Sonuc kaydedildi. Toplam 0 olunca WinCC RESET.'
  }
  Check-Cell
  if($phase -ne 'Idle' -and (!(Is-On $h.Connected) -or $s -eq 90)){throw "PLC link/state $s fault $($h.FaultCode)"}
  switch($phase){
   Idle {
    Check-Supervisor
    if($s -eq 0 -and (Is-On $h.Connected) -and $h.Total -eq '0' -and !(Is-On $h.HmiStart) -and !(Is-On $h.HmiReset)){
     Check-Initial
     $phase='Ready';$clock.Restart()
    }
    if($clock.Elapsed.TotalSeconds -gt 300){throw 'PLC idle timeout'}
   }
   Ready {
    Check-Station
    Check-Initial
    if($s -eq 10 -and !(Is-On $h.HmiStart) -and !(Is-On $h.StartReq)){$armed=$true}
    if($s -eq 20){
     Assert-Start $h $prev $armed
     $armed=$false
     Start-Lot
     $phase='Starting';$clock.Restart()
     Report "Start accepted - request sample to RAPID $($tick.ElapsedMilliseconds) ms"
    }
    if($phase -eq 'Ready' -and !$Background -and $clock.Elapsed.TotalSeconds -gt 180){throw 'Start expired'}
   }
   Starting {
    if("$($c.Rapid.ExecutionStatus)" -eq 'Running' -and (Num ppCycles) -eq 0 -and (Num qcOK) -eq 0 -and (Num qcNOK) -eq 0){
     $phase='Run';$clock.Restart()
    }elseif($clock.Elapsed.TotalSeconds -gt 3){throw 'No new lot'}
   }
   Run {
    $new=Num ppCycles
    $ok=Num qcOK
    $nok=Num qcNOK
    if($new -eq (Num ppCycles) -and $ok+$nok -eq $new){
     if($new -lt $n -or $ok -lt $a -or $nok -lt $b){throw 'Count decreased'}
     $n=$new;$a=$ok;$b=$nok
    }
    if($clock.Elapsed.TotalSeconds -gt 1200){throw 'Run timeout'}
    if("$($c.Rapid.ExecutionStatus)" -eq 'Stopped'){
     Check-Home
     # RAPID can stop between the count sample and the status read.
     $finalN=Num ppCycles
     $finalOK=Num qcOK
     $finalNOK=Num qcNOK
     if($finalN -ne 30 -or $finalOK+$finalNOK -ne $finalN -or $finalOK -lt $a -or $finalNOK -lt $b -or $finalN -ne (Num ppCycles)){throw 'Final count mismatch'}
     $n=$finalN;$a=$finalOK;$b=$finalNOK
     if($n -ne 30 -or $s -ne 30){throw 'Incomplete lot'}
     $phase='FinalCounts';$clock.Restart();$confirmed=$false
     Report "Source complete $a/$b. PLC readback bekleniyor."
    }
   }
   FinalCounts {
    Check-Home
    if($s -ne 30 -or $clock.Elapsed.TotalSeconds -gt 10){throw "Final counts timeout/state $s total=$($h.Total)"}
    if($h.Total -eq '30' -and $h.CountOK -eq "$a" -and $h.CountNOK -eq "$b" -and (Is-On $h.Busy)){
     $phase='Done';$clock.Restart();Report "PLC counts confirmed $a/$b"
    }
   }
   Done {
    if(Test-LotAck $h $a $b){
     if(!$confirmed){
      if(!$Test){[IO.File]::Move($ticket,$pending)}
      Report "PLC Done confirmed $a/$b. Toplam 30. $holdSeconds saniye sonra sayaclar sifirlanacak."
      $clock.Restart()
     }
     $confirmed=$true
    }elseif($confirmed -or $clock.Elapsed.TotalSeconds -gt 10){throw "PLC Done missing state=$s total=$($h.Total)"}
   }
   Release {
    if($s -eq 0 -and $h.Total -eq '0'){Report 'PLC RESET OK';$phase='Exit'}
   }
  }
  if($phase -eq 'Exit'){break}
  if($tick.Elapsed.TotalMilliseconds -gt 2300){throw 'Read timeout'}
  $sendPhase=if($phase -eq 'FinalCounts'){'Run'}else{$phase}
  if($phase -eq 'Ready' -and $prev -eq 10 -and $prevSend -eq 'Ready' -and $lastWrite.ElapsedMilliseconds -lt 320){
   $prev=$s
   Start-Sleep -Milliseconds 100
   continue
  }
  $beat=1-$beat
  $f=Frame $sendPhase $a $b $n $beat
  Write-Panel $f
  $prevSend=$phase
  $lastWrite.Restart()
  $line="$phase PLC=$s Fault=$($h.FaultCode) Connected=$($h.Connected) Counts=$a/$b TotalPLC=$($h.Total)"
  if($old -ne $line){Report $line;$old=$line}
  $prev=$s
  if($phase -eq 'Starting'){Start-Sleep -Milliseconds 40}
  elseif($phase -eq 'Ready'){Start-Sleep -Milliseconds 100}
  else{Start-Sleep -Milliseconds 350}
 }
}
if($Test){
 $h=@{StateNo='20';StartReq='TRUE';Connected='TRUE';LinkValid='TRUE';HmiReset='FALSE';Fault='FALSE';Total='0';FaultCode='0'}
 Assert-Start $h 10 $true
 foreach($i in 1..6){
  $blocked=$false
  $bad=$h.Clone()
  try{
   switch($i){
    1 {Assert-Start $bad 0 $true}
    2 {Assert-Start $bad 10 $false}
    3 {$bad.Connected='FALSE';Assert-Start $bad 10 $true}
    4 {$bad.HmiReset='TRUE';Assert-Start $bad 10 $true}
    5 {$null=Frame Ready 25 5 30 1}
    6 {$null=Frame Done 24 5 29 0}
   }
  }catch{$blocked=$true}
  if(!$blocked){throw "Case $i"}
 }
 $a=0;$b=0
 foreach($row in Import-Csv .\M5.csv -Delimiter ';'){
  if($row.Sonuc -eq 'OK'){$a++}else{$b++}
  $f=Frame Run $a $b ([int]$row.Parca) ($a%2)
  if(!$f.CellBusy -or $f.CellDone){throw 'Busy'}
 }
 $f=Frame Done $a $b 30 1
 if(!$f.CellDone -or $f.CellBusy -or $a -ne 25 -or $b -ne 5){throw 'Done'}
 'OFFLINE PASS 6 rejection cases, 30 rows, 25/5, Done'
 return
}
$log=Join-Path $PSScriptRoot 'TestLog.txt'
$phase="Preflight";$active=$false
$lock=[Threading.Mutex]::new($false,'Local\SS_M6_Lot')
if(!$lock.WaitOne(0)){throw 'M6 already running'}
try{
 if(!(Get-Process S7PLCSIMV21 -ErrorAction SilentlyContinue)){throw 'PLCSIM V21 kapali'}
 $session=Get-Process Vrchost64
 $sessionPid=$session.Id
 $sessionTime=$session.StartTime.Ticks
 $ticket=Join-Path $PSScriptRoot "lot-$sessionTime.used"
 $pending="$ticket.reset-pending"
 $resetOnly=Test-Path -LiteralPath $pending
 Check-Station
 if(Test-Path $ticket){throw 'Bu oturumda parti kullanildi. Bos M6_WinCC projesini yeniden acin.'}
 $h=Wait-Panel
 if(!$resetOnly){
 $stale=$Background -and (Test-StaleLink $h (Is-On $h.Heartbeat))
 if(!$stale){foreach($k in 'LinkValid','Connected','StartReq','HmiStart','HmiReset','CellBusy','CellDone','CellReady'){
  if(Is-On $h[$k]){throw "Once Izle penceresinde Q ile durdurun - $k"}
 }}
 if($h.StateNo -notin '0','90'){throw "PLC State $($h.StateNo)"}
 }
$ErrorActionPreference='Stop'
[void][Reflection.Assembly]::LoadFrom('C:\Program Files (x86)\ABB\RobotStudio 2026\Bin\ABB.Robotics.Controllers.PC.dll')
$scan=[ABB.Robotics.Controllers.Discovery.NetworkScanner]::new()
$scan.Scan()
$v=@($scan.Controllers|Where-Object {$_.IsVirtual -and $_.IPAddress.ToString() -eq '127.0.0.1' -and $_.SystemName -eq 'Clean_E10_7216'})
$vc=@($v |Where-Object {$_.SystemId -eq [guid]'00000000-0000-0000-0000-000000000000'})
if($vc.Count -ne 1 -or $v.Count -ne 1){throw 'M5 unavailable'}
$expectedDir='LOCAL_CONFIGURATION_REQUIRED'
$dir=$vc[0].BaseDirectory
if($dir -is [IO.DirectoryInfo]){$dir=$dir.FullName}
if([string]::IsNullOrWhiteSpace([string]$dir)){
 $meta=[xml](Get-Content -LiteralPath "$expectedDir\rsmeta.xml" -Raw)
 if($meta.RobotStudioData.SystemPath -ne $expectedDir){throw 'M5 path mismatch'}
 $startup=Get-Content -LiteralPath "$expectedDir\internal\startup.log" -Raw
 if($startup -notmatch 'Virtual controller process started \(pid (\d+), system id \{([0-9a-f-]+)\}, started by RobVC pid (\d+)\)'){throw 'M5 startup missing'}
 $hostPid=[int]$Matches[1];$systemGuid=[guid]$Matches[2];$parentPid=[int]$Matches[3]
 if($systemGuid -ne $vc[0].SystemId -or (Get-Process -Id $hostPid).ProcessName -ne 'Vrchost64' -or (Get-Process -Id $parentPid).ProcessName -ne 'RobVC'){throw 'M5 process mismatch'}
 $port=[int]$vc[0].RobApiPort
 if(!(netstat.exe -ano -p TCP | Where-Object {$_ -match "^\s*TCP\s+(?:0\.0\.0\.0|127\.0\.0\.1):$port\s+0\.0\.0\.0:0\s+\S+\s+$hostPid\s*$"})){throw 'M5 controller port mismatch'}
 Report "M5 verified by startup log and local process $hostPid"
}elseif([string]$dir -ne $expectedDir){throw 'M5 directory mismatch'}
$c=[ABB.Robotics.Controllers.Controller]::Connect($vc[0],[ABB.Robotics.Controllers.ConnectionType]::Standalone,$false)
try{
$c.Logon([ABB.Robotics.Controllers.UserInfo]::DefaultUser)
 if($resetOnly){
  Report 'Completed lot recovery - RESET only, start disabled'
  $old=''
  while($true){
   Check-Station
   Check-Home
   if((Num ppCycles) -ne 30 -or !(Test-Path -LiteralPath $pending)){throw 'Completed lot required'}
   $h=Read-Panel
   Assert-ResetPanel $h (Num qcOK) (Num qcNOK)
   $line="ResetOnly PLC=$($h.StateNo) Fault=$($h.FaultCode) Connected=$($h.Connected) Total=$($h.Total)"
   if($line -ne $old){Report $line;$old=$line}
   if($h.StateNo -eq '0'){
    [IO.File]::Move($pending,$ticket)
    Report 'PLC RESET OK'
    return
   }
   $active=$true
   Write-Panel (Frame Release 0 0 0 (1-[int](Is-On $h.Heartbeat)))
   Start-Sleep -Milliseconds 400
  }
 }



 Report "M6 sanal test - ABB $($c.State) $($c.OperatingMode) - RAPID $($c.Rapid.ExecutionStatus)"
 Report 'M6_WinCC - tek parti. Bos cikis ve ilerleyen simulasyon saati gerekli. Yalniz WinCC BASLAT ile hareket eder.'
 $preflight=[Diagnostics.Stopwatch]::StartNew()
 $lastReason=''
 while($true){
  try{Check-Initial;break}catch{
   $reason=$_.Exception.Message
   if($reason -notmatch '^(ABB MotorsOff Auto|di(PPPickPresent|GripperOpened)=0 expected 1)$' -or "$($c.Rapid.ExecutionStatus)" -ne 'Stopped' -or $preflight.Elapsed.TotalSeconds -ge 240){throw}
   if($lastReason -ne $reason){Report "Hazirlik bekleniyor (Q iptal) $reason";$lastReason=$reason}
   Check-Supervisor
   if(!$Background -and [Console]::KeyAvailable -and [Console]::ReadKey($true).Key -eq 'Q'){return}
   Start-Sleep -Milliseconds 750
  }
 }
 if($stale){
  $beatBefore=Is-On $h.Heartbeat
  $readyBefore=Is-On $h.CellReady
  foreach($i in 1..18){
   Start-Sleep -Milliseconds 260
   $sample=Read-Panel
   if(!(Test-StaleLink $sample $beatBefore) -or (Is-On $sample.CellReady) -ne $readyBefore){throw 'Link changed during recovery'}
  }
  Check-Station
  Check-Initial
  if(Test-Path $ticket){throw 'Lot already used'}
  Write-Panel @{LinkValid=0;CellReady=0;Heartbeat=0}
  Report 'Stale link cleared after watchdog. PLC fault retained for WinCC RESET.'
 }
 $h=Wait-Panel
 if((Is-On $h.LinkValid) -or (Is-On $h.StartReq) -or (Is-On $h.HmiStart) -or $h.StateNo -notin '0','90'){throw 'Not idle'}
 $holdSeconds=60; . $m6Loop
 if($phase -eq 'Exit' -and (Test-Path -LiteralPath $pending)){[IO.File]::Move($pending,$ticket)}
 }finally{$c.Dispose()}
}catch{Report "HATA $($_.Exception.GetBaseException().Message) - $_ - satir $($_.InvocationInfo.ScriptLineNumber)";exit 1}
finally{
 if($active){try{Write-Panel @{LinkValid=0;Heartbeat=0;CellReady=0;CellBusy=0;CellDone=0}}catch{Report "Link kapatma $_"}}
 Close-M6Channel
 $lock.ReleaseMutex();$lock.Dispose()
}









