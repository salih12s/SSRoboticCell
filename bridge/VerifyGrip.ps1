$ErrorActionPreference="Stop"
. "$PSScriptRoot/Cevrim.ps1" -Test
$c=[pscustomobject]@{IsVirtual=$true;SystemId=[guid]'00000000-0000-0000-0000-000000000000';OperatingMode="Auto";State="MotorsOn";Rapid=@{ExecutionStatus="Running"};IOSystem=[pscustomobject]@{}}
$c.IOSystem|Add-Member ScriptMethod GetSignal {param($name)
 $obj=[pscustomobject]@{Value=[int]($name -eq 'doGripperOpen')}
 $obj | Add-Member ScriptMethod Dispose {}
 return $obj
}
function Num($key,$module){if($key -eq 'ppFault'){return 0};return $script:gCode}
$phase='Run'
foreach($val in 0,4,0,4,0){$script:gCode=$val;Check-Cell}
foreach($val in 1,2,3,4,5){
 $script:gCode=$val
 if($val -eq 4){$c.Rapid.ExecutionStatus='Stopped'}
 $caught=$false
 try{Check-Cell}catch{if($_.Exception.Message -notlike 'ABB gripperFault=*'){throw};$caught=$true}
 if(!$caught){throw "Missed $val"}
}
'PASS transient grip and latched faults'
