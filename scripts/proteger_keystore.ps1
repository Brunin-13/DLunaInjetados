param(
    [string]$Destino = (Join-Path $env:LOCALAPPDATA 'DLuna\assinatura'),
    [switch]$RemoverOriginal
)

# Tira o keystore de assinatura de dentro da pasta do projeto.
#
# A pasta do projeto costuma ser copiada para OneDrive/Drive, pendrive ou outro
# PC. O keystore não vai para o Git, mas pode ir junto nessa cópia. Este script
# copia a chave para uma pasta local do Windows (fora do repositório), aponta o
# android/key.properties para o novo caminho e, se você pedir, apaga o original.
#
# Uso:
#   .\scripts\proteger_keystore.ps1
#   .\scripts\proteger_keystore.ps1 -RemoverOriginal
#
# Depois de rodar, guarde uma cópia da pasta de destino em local seguro (cofre
# de senhas ou unidade criptografada). Sem o keystore não há atualização por
# cima de uma instalação existente.

$ErrorActionPreference = 'Stop'
$raiz = Split-Path -Parent $PSScriptRoot
$propriedades = Join-Path $raiz 'android\key.properties'
$keystore = Join-Path $raiz 'android\app\upload-keystore.jks'
$arquivoDestino = Join-Path $Destino 'upload-keystore.jks'

if (-not (Test-Path $propriedades)) {
    throw "Não encontrei android\key.properties. Nada para proteger."
}
if (-not (Test-Path $keystore)) {
    throw "Não encontrei android\app\upload-keystore.jks. Confira o storeFile em key.properties."
}
if ((Test-Path $arquivoDestino) -and -not $RemoverOriginal) {
    throw "Já existe um keystore em $Destino. Confira antes de sobrescrever."
}

New-Item -ItemType Directory -Force -Path $Destino | Out-Null

Copy-Item $keystore $arquivoDestino -Force
Copy-Item $propriedades (Join-Path $Destino 'key.properties') -Force

$caminhoGradle = ($arquivoDestino -replace '\\', '/')
$linhas = Get-Content $propriedades -Encoding UTF8 | ForEach-Object {
    if ($_ -match '^storeFile\s*=') { "storeFile=$caminhoGradle" } else { $_ }
}
Set-Content -Path $propriedades -Value $linhas -Encoding UTF8

if ($RemoverOriginal) {
    Remove-Item $keystore -Force
    Write-Host "Keystore movido para: $arquivoDestino" -ForegroundColor Green
} else {
    Write-Host "Keystore copiado para: $arquivoDestino" -ForegroundColor Green
    Write-Host "O original continua em android\app\upload-keystore.jks." -ForegroundColor Yellow
    Write-Host "Rode de novo com -RemoverOriginal depois de conferir o build." -ForegroundColor Yellow
}

Write-Host ""
Write-Host "Faça backup de $Destino em local seguro (cofre de senhas ou unidade criptografada)." -ForegroundColor Cyan
Write-Host "O android/key.properties agora aponta para o caminho absoluto." -ForegroundColor Cyan
