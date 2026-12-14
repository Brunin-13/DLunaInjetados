param(
    [Parameter(Mandatory)][string]$Versao,
    [Parameter(Mandatory)][int]$Build,
    [string]$Apk = 'dist\DLunaInjetados-arm64-v8a.apk',
    [string]$Notas = '',
    [string]$NotasArquivo = '',
    [string]$Saida = 'dist\latest.json'
)

# Gera um latest.json com o SHA-256 do APK, para publicar junto da release.
#
# Serve para corrigir/refazer o manifesto sem passar pelo workflow, por exemplo
# quando o APK foi montado localmente. O aplicativo só instala se o hash bater.
#
# Uso:
#   .\scripts\gerar_manifesto.ps1 -Versao 1.9.2.9 -Build 36 `
#       -NotasArquivo notas.txt
#
# Suba o APK e o latest.json nos assets da release mais recente. O app lê
# sempre o latest.json da release mais recente, não o do repositório.

$ErrorActionPreference = 'Stop'
$raiz = Split-Path -Parent $PSScriptRoot
Set-Location $raiz

if ($Versao -notmatch '^\d+\.\d+\.\d+(\.\d+)?$') {
    throw "Versão inválida: '$Versao'. Use 1.9.2.9 ou 1.9.2."
}
if ($Build -lt 1) {
    throw "Build inválido: $Build."
}
if (-not (Test-Path $Apk)) {
    throw "APK não encontrado: $Apk"
}

if ($NotasArquivo) {
    if (-not (Test-Path $NotasArquivo)) {
        throw "Arquivo de notas não encontrado: $NotasArquivo"
    }
    $Notas = (Get-Content $NotasArquivo -Raw -Encoding UTF8).Trim()
}
if ([string]::IsNullOrWhiteSpace($Notas)) {
    $Notas = "Versão $Versao ($Build)."
}

$hash = (Get-FileHash $Apk -Algorithm SHA256).Hash.ToLower()
$nome = Split-Path $Apk -Leaf

$manifesto = [ordered]@{
    version      = $Versao
    build_number = $Build
    sha256       = $hash
    apk_paths    = [ordered]@{
        'arm64-v8a' = $nome
    }
    release_notes = $Notas
}

$json = $manifesto | ConvertTo-Json -Depth 4
$pastaSaida = Split-Path $Saida -Parent
if ($pastaSaida) {
    New-Item -ItemType Directory -Force -Path $pastaSaida | Out-Null
}

# Sem BOM: o app lê o arquivo como UTF-8 estrito.
[IO.File]::WriteAllText(
    (Join-Path (Get-Location) $Saida),
    $json + "`n",
    (New-Object System.Text.UTF8Encoding($false))
)

Write-Host "Manifesto gerado: $Saida" -ForegroundColor Green
Write-Host "  versão: $Versao ($Build)"
Write-Host "  APK:    $nome"
Write-Host "  SHA-256: $hash" -ForegroundColor Cyan
Write-Host "Publique o APK e o latest.json juntos na release." -ForegroundColor Yellow
