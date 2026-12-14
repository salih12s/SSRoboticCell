$ErrorActionPreference='Stop'
. "$PSScriptRoot/Alarms.ps1"
$fmt=@{PLC='Run PLC=90 Fault={0}';ABB='HATA ABB ppFault={0}';GRIP='HATA ABB gripperFault={0}'}
$n=0
foreach($kind in $fmt.Keys){
 foreach($code in $alarmMap[$kind].Keys){
  $line=Get-CellAlarm ($fmt[$kind] -f $code)
  if($line -ne "$kind-$code | $($alarmMap[$kind][$code])"){throw $line}
  $n++
 }
}
if($n -ne 22 -or (Get-CellAlarm 'Run PLC=30 Fault=0') -or (Get-CellAlarm 'Start accepted')){throw 'Counts or false positive'}
if((Get-CellAlarm 'HATA PLC link/state 90 fault 10') -notlike 'PLC-10*'){throw 'PLC'}
if((Get-CellAlarm 'HATA Timeout - Timeout') -notlike 'Open Pipe*'){throw 'Pipe'}
Write-Output "PASS $n codes, PLC disconnect, timeout, normal states"
