. "$PSScriptRoot/Cevrim.ps1" -Test
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$script:state=0;$script:i=0;$script:count=0;$script:times=0
$script:c=@{Rapid=@{ExecutionStatus='Stopped'}}
function Report($msg){Write-Host $msg}
function Check-Cell{}
function Check-Initial{}
function Check-Station{};function Check-Home{}
function Start-Lot{$script:times++;$script:c.Rapid.ExecutionStatus='Running'}
function Num($k){if($k -eq 'ppCycles'){return $script:count};if($k -eq 'qcOK'){return [Math]::Min(25,$script:count)};return [Math]::Max(0,($script:count-25))}
function Read-Panel{
 $script:i++;if($script:i -eq 1){throw "Timeout"}
 if($script:i -gt 55){throw 'Timeout'}
 return @{StateNo=[string]$script:state;FaultCode='0';Connected='TRUE';LinkValid='TRUE';Total=[string]$script:count;StartReq=($script:state -eq 20);HmiReset='FALSE';HmiStart='FALSE';Fault='FALSE';Busy=($script:state -eq 30);Done=($script:state -eq 40);CountOK='25';CountNOK='5'}
}
function Write-Panel($frame){
 if($frame.CellReady){if($script:state -eq 10){$script:state=20}else{$script:state=10}}
 if($frame.CellBusy){$script:state=30;if($script:count -lt 30){$script:count++}else{$script:c.Rapid.ExecutionStatus='Stopped'}}
 if($frame.CellDone){$script:state=40}
 if($phase -eq 'Release'){$script:state=0;$script:count=0}
}

$holdSeconds=0
function Start-Sleep {}
. $m6Loop
if($script:times -ne 1 -or $phase -ne 'Exit' -or !$confirmed){throw 'start qty'}
'PASS MOCK START ONCE + RESET'

