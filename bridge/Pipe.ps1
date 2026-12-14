$ErrorActionPreference='Stop'
$script:m6Channel=$null
$script:m6ReadRetries=0
$script:m6Opens=0
function Close-M6Channel {
 if($null -ne $script:m6Channel){
  $script:m6Channel.Stream.Dispose()
  $script:m6Channel=$null
 }
}
function Open-M6Channel {
 $stream=[IO.Pipes.NamedPipeClientStream]::new('.','HmiRuntime',[IO.Pipes.PipeDirection]::InOut,[IO.Pipes.PipeOptions]::Asynchronous)
 try {
  $stream.Connect(250)
  $writer=[IO.StreamWriter]::new($stream,[Text.UTF8Encoding]::new($false))
  $writer.AutoFlush=$true
  $script:m6Channel=@{Stream=$stream;Writer=$writer;Reader=[IO.StreamReader]::new($stream)}
  $script:m6Opens++
 }catch{$stream.Dispose();throw}
}
function Invoke-M6Pipe($tags,[ValidateSet('ReadTag','WriteTag')]$method='ReadTag'){
 # Single outstanding request. Discard late replies with the disconnected stream.
 $timer=[Diagnostics.Stopwatch]::StartNew()
 $read=$method -eq 'ReadTag'
 for($attempt=0;$attempt -lt 2;$attempt++){
  try{
   if($null -eq $script:m6Channel){Open-M6Channel}
   $cookie=[guid]::NewGuid().ToString()
   $wire=@{Message=$method;Params=@{Tags=$tags};ClientCookie=$cookie}|ConvertTo-Json -Compress -Depth 5
   if(!$script:m6Channel.Writer.WriteLineAsync($wire).Wait(200)){throw [TimeoutException]::new('Timeout')}
   $remaining=if($read -and $attempt -eq 0){650}else{1500}
   $remaining=[int]($remaining-$timer.ElapsedMilliseconds)
   if($remaining -le 0){throw [TimeoutException]::new('Timeout')}
   $response=$script:m6Channel.Reader.ReadLineAsync()
   if(!$response.Wait($remaining)){throw [TimeoutException]::new('Timeout')}
   if($null -eq $response.Result){throw [IO.EndOfStreamException]::new('Open Pipe EOF')}
   $reply=ConvertFrom-Json -InputObject $response.Result
   if($reply.ClientCookie -cne $cookie -or $reply.Message -cne "Notify$method"){throw 'Unexpected WinCC response'}
   return $reply
  }catch{
   Close-M6Channel
   $cause=$_.Exception.GetBaseException()
   if(!$read -or $attempt -ne 0 -or $timer.ElapsedMilliseconds -gt 950 -or
      ($cause -isnot [TimeoutException] -and $cause -isnot [IO.IOException])){throw}
   $script:m6ReadRetries++
  }
 }
}
