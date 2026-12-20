# Makes HideNseek.zip: just the files the game needs, in a HideNseek folder.
$ErrorActionPreference = 'Stop'
$staging = Join-Path ([IO.Path]::GetTempPath()) ([Guid]::NewGuid())
$folder = New-Item -ItemType Directory -Path (Join-Path $staging 'HideNseek')
Copy-Item (Join-Path $PSScriptRoot '*.lua'), (Join-Path $PSScriptRoot '*.toc') $folder
Compress-Archive -Path $folder -DestinationPath (Join-Path $PSScriptRoot 'HideNseek.zip') -Force
Remove-Item -Recurse -Force $staging
