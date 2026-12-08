# Gera assets/sql/instalacao.sql: o SQL unico que o aplicativo mostra na tela
# "Criar minha empresa" para montar um Supabase novo do zero.
#
# Rode sempre que mudar o schema ou uma migration:
#   powershell -ExecutionPolicy Bypass -File scripts\gerar-sql-instalacao.ps1

param(
    [string]$Destino = "assets/sql/instalacao.sql"
)

$ErrorActionPreference = "Stop"
$raiz = Split-Path -Parent $PSScriptRoot

$partes = @(
    "supabase\schema.sql",
    "supabase\migrations\20261207_perfis_nomes.sql",
    "supabase\migrations\20261208_fabrica_acesso.sql"
)

$utf8 = New-Object System.Text.UTF8Encoding($false)
$sb = New-Object System.Text.StringBuilder

[void]$sb.AppendLine("-- ============================================================")
[void]$sb.AppendLine("-- DLuna Calcados - instalacao completa do banco (Supabase)")
[void]$sb.AppendLine("-- Cole TODO este arquivo no SQL Editor do projeto novo.")
[void]$sb.AppendLine("-- Pode rodar mais de uma vez: nao apaga dados.")
[void]$sb.AppendLine("-- ============================================================")
[void]$sb.AppendLine("")

foreach ($parte in $partes) {
    $caminho = Join-Path $raiz $parte
    if (-not (Test-Path $caminho)) {
        throw "Arquivo nao encontrado: $caminho"
    }
    [void]$sb.AppendLine("-- ============================================================")
    [void]$sb.AppendLine("-- $($parte.Replace('\', '/'))")
    [void]$sb.AppendLine("-- ============================================================")
    $conteudo = [System.IO.File]::ReadAllText($caminho, $utf8)
    [void]$sb.AppendLine($conteudo)
    [void]$sb.AppendLine("")
}

$saida = Join-Path $raiz $Destino
$pasta = Split-Path -Parent $saida
if (-not (Test-Path $pasta)) {
    New-Item -ItemType Directory -Path $pasta | Out-Null
}
[System.IO.File]::WriteAllText($saida, $sb.ToString(), $utf8)

$linhas = ($sb.ToString() -split "`n").Count
Write-Output "Gerado $Destino ($linhas linhas)."
