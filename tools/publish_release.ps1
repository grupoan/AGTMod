$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
Push-Location $root
try{
 if(git status --porcelain){throw 'Confirme e envie as alteracoes do repositorio antes de publicar a versao.'}
 python (Join-Path $PSScriptRoot 'build_release.py')
 if($LASTEXITCODE -ne 0){throw 'Falha ao montar a versao.'}
 $meta=Get-Content -LiteralPath (Join-Path $root 'dist/release-meta.json') -Raw|ConvertFrom-Json
 $assets=@(Get-ChildItem -LiteralPath $meta.folder -File|ForEach-Object {$_.FullName})
 $notes=Join-Path $root ('docs/update-'+$meta.version+'.md')
 gh release create ('v'+$meta.version) @assets --repo grupoan/AGTMod --title ('AdminGT '+$meta.version+' - Normal') --notes-file $notes --target main
 if($LASTEXITCODE -ne 0){throw 'Falha ao publicar a release.'}
}finally{Pop-Location}
