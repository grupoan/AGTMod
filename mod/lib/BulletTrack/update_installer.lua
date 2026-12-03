-- Fixed local helper. Remote manifests supply data only, never PowerShell code.
return [=[param([Parameter(Mandatory=$true)][string]$Plan,[int]$WaitPid=0,[switch]$ValidateOnly)
$ErrorActionPreference='Stop'
$stage=[IO.Path]::GetDirectoryName([IO.Path]::GetFullPath($Plan))
$result=Join-Path $stage 'result.json'
function Report($status,$message){
 @{status=$status;message=$message}|ConvertTo-Json|Set-Content -LiteralPath ($result+'.tmp') -Encoding UTF8
 Move-Item -LiteralPath ($result+'.tmp') -Destination $result -Force
}
function FileHash([string]$path){
 $stream=[IO.File]::OpenRead($path);$hash=[Security.Cryptography.SHA256]::Create()
 try{return [BitConverter]::ToString($hash.ComputeHash($stream)).Replace('-','').ToLowerInvariant()}
 finally{$stream.Dispose();$hash.Dispose()}
}
$mutex=$null;$locked=$false;$changed=@()
try{
 $allowed=@('AdminGT.lua','cf_monitor','cf_panel','curl_job','event_prints','f11_gesture','grade_cf','ip_lookup','noreload_history','obs_bridge','obs_codec','print_share','r2_prints','sprint_monitor','voice_device','voice_message','weapon_monitor','forum_direct','forum_html','github_source','github_io','cf_schedule','cf_agenda','update_policy','mod_update','update_installer')|ForEach-Object {if($_ -eq 'AdminGT.lua'){$_}else{'lib/BulletTrack/'+$_+'.lua'}}
 $planData=Get-Content -LiteralPath $Plan -Raw -Encoding UTF8|ConvertFrom-Json
 $target=[IO.Path]::GetFullPath([string]$planData.target).TrimEnd('\')
 if($planData.channel -ne 'normal' -or $planData.version -notmatch '^\d+\.\d+\.\d+$' -or @($planData.files).Count -lt 1 -or @($planData.files).Count -gt 30){throw 'Plano invalido.'}
 if(-not(Test-Path -LiteralPath (Join-Path $target 'AdminGT.lua'))){throw 'Instalacao normal nao encontrada.'}
 $seen=@{}
 function CheckFiles {
  foreach($f in $planData.files){
   $name=[string]$f.path
   if($allowed -cnotcontains $name -or $f.sha256 -notmatch '^[a-f0-9]{64}$' -or $f.slot -notmatch '^file_\d+\.lua$'){throw 'Arquivo fora da lista permitida.'}
   $src=[IO.Path]::GetFullPath((Join-Path $stage $f.slot));$dst=[IO.Path]::GetFullPath((Join-Path $target $name))
   if(-not $src.StartsWith($stage+'\',[StringComparison]::OrdinalIgnoreCase) -or -not $dst.StartsWith($target+'\',[StringComparison]::OrdinalIgnoreCase)){throw 'Caminho fora da atualizacao.'}
   foreach($p in @($src,$dst,[IO.Path]::GetDirectoryName($dst),(Join-Path $target 'lib'))){if(Test-Path -LiteralPath $p){if((Get-Item -LiteralPath $p).Attributes -band [IO.FileAttributes]::ReparsePoint){throw 'Redirecionamento de pasta nao permitido.'}}}
   $item=Get-Item -LiteralPath $src
   if($item.Length -ne $f.size -or (FileHash $src) -ne $f.sha256){throw 'Download alterado ou incompleto.'}
   if(Test-Path -LiteralPath $dst){
    $hash=FileHash $dst
    if($hash -ne $f.before -and $hash -ne $f.sha256){throw 'Arquivo local mudou; atualizacao cancelada.'}
   }elseif($f.before){throw 'Arquivo local removido; atualizacao cancelada.'}
  }
 }
 foreach($f in $planData.files){if($seen.ContainsKey([string]$f.path)){throw 'Arquivo repetido.'};$seen[[string]$f.path]=$true}
 if(-not $seen.ContainsKey('AdminGT.lua') -or -not $seen.ContainsKey('lib/BulletTrack/github_source.lua')){throw 'Atualizacao incompleta.'}
 CheckFiles
 if($ValidateOnly){Report 'validated' 'Arquivos verificados.';exit 0}
 if($WaitPid -le 0){throw 'Processo do GTA nao informado.'}
 $mutex=New-Object Threading.Mutex($false,'Local\AdminGTNormalUpdater')
 $locked=$mutex.WaitOne(0);if(-not $locked){throw 'Outra atualizacao esta em andamento.'}
 Report 'waiting' 'Aguardando o GTA fechar.'
 $game=Get-Process -Id $WaitPid -ErrorAction SilentlyContinue
 if($game -and -not $game.WaitForExit(86400000)){throw 'O GTA continuou aberto; tente novamente.'}
 CheckFiles
 $backup=Join-Path $stage 'backup';New-Item -ItemType Directory -Path $backup -Force|Out-Null
 foreach($f in $planData.files){
  $dst=Join-Path $target $f.path;$src=Join-Path $stage $f.slot
  $exists=Test-Path -LiteralPath $dst;$old=Join-Path $backup $f.slot
  if($exists){[IO.File]::Copy($dst,$old,$true)}
  [IO.File]::Copy($src,$dst+'.agt-update.tmp',$true)
  if($exists){[IO.File]::Replace($dst+'.agt-update.tmp',$dst,[NullString]::Value)}else{[IO.File]::Move($dst+'.agt-update.tmp',$dst)}
  $changed+=@{dest=$dst;old=$old;existed=$exists}
  if((FileHash $dst) -ne $f.sha256){throw 'Falha ao verificar a instalacao.'}
 }
 Report 'installed' ('AdminGT '+$planData.version+' instalado. Configuracoes preservadas.')
}catch{
 foreach($old in $changed){
  if($old.existed){[IO.File]::Copy($old.old,$old.dest,$true)}elseif(Test-Path -LiteralPath $old.dest){Remove-Item -LiteralPath $old.dest -Force}
 }
 Report 'failed' $_.Exception.Message
 exit 1
}finally{if($locked){$mutex.ReleaseMutex()};if($mutex){$mutex.Dispose()}}
]=]
