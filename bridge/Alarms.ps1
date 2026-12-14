$alarmMap=Get-Content "$PSScriptRoot/alarms.json" -Raw -Encoding utf8|ConvertFrom-Json -AsHashtable
function Get-CellAlarm([string]$message){
 if($message -match 'ABB ppFault=(\d+)'){$kind='ABB'}
 elseif($message -match 'ABB gripperFault=(\d+)'){$kind='GRIP'}
 elseif($message -match '(?:PLC link/state \d+ fault |PLC=\d+ Fault=)(\d+)'){$kind='PLC'}
 elseif($message -match '^HATA Timeout\b'){return 'Open Pipe yanıtı alınamadı. Robot bağımsız çalışıyor olabilir.'}
 else{return ''}
 $code=$Matches[1]
 if($code -eq '0'){return ''}
 $title=$alarmMap[$kind][$code]
 if(!$title){$title='Tanımsız hata'}
 return "$kind-$code | $title"
}
