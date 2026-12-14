param(
    [switch]$Universal
)

$ErrorActionPreference = 'Stop'
$raiz = Split-Path -Parent $PSScriptRoot
Set-Location $raiz

$pastaSaida = Join-Path $raiz 'dist'
New-Item -ItemType Directory -Force -Path $pastaSaida | Out-Null

$momento = Get-Date -Format 'yyyy-MM-dd_HH-mm-ss'
$arquivoErro = Join-Path $pastaSaida "erro-build-$momento.txt"
$script:ultimaSaidaFlutter = ''

function Invoke-Flutter {
    param([string[]]$Argumentos)

    # Durante o build, o Flutter escreve no stderr; não deixar isso virar erro fatal.
    $ErrorActionPreference = 'Continue'
    $saida = & flutter @Argumentos 2>&1
    $codigo = $LASTEXITCODE
    $ErrorActionPreference = 'Stop'

    $texto = ($saida | Out-String)
    $script:ultimaSaidaFlutter = $texto
    $saida | ForEach-Object { Write-Host $_ }

    if ($codigo -ne 0) {
        throw "Falha no comando 'flutter $($Argumentos -join ' ')' (código $codigo)."
    }
}

try {
    if ($Universal) {
        # Um único arquivo, compatível com qualquer celular Android. É maior.
        Write-Host 'Gerando APK universal...' -ForegroundColor Cyan
        Invoke-Flutter @('build', 'apk', '--release')
        $arquivos = @(
            @{
                Origem = 'build\app\outputs\flutter-apk\app-release.apk'
                Destino = 'DLunaInjetados.apk'
            }
        )
    } else {
        # Três arquivos menores; o celular baixa apenas o da própria arquitetura.
        Write-Host 'Gerando APKs por arquitetura...' -ForegroundColor Cyan
        Invoke-Flutter @('build', 'apk', '--release', '--split-per-abi', '-Pforce-version-code-ignoring-abi=true')
        $arquivos = @(
            @{
                Origem = 'build\app\outputs\flutter-apk\app-armeabi-v7a-release.apk'
                Destino = 'DLunaInjetados-armeabi-v7a.apk'
            },
            @{
                Origem = 'build\app\outputs\flutter-apk\app-arm64-v8a-release.apk'
                Destino = 'DLunaInjetados-arm64-v8a.apk'
            },
            @{
                Origem = 'build\app\outputs\flutter-apk\app-x86_64-release.apk'
                Destino = 'DLunaInjetados-x86_64.apk'
            }
        )
    }

    foreach ($arquivo in $arquivos) {
        $origem = Join-Path $raiz $arquivo.Origem
        if (-not (Test-Path $origem)) {
            throw "APK não encontrado: $origem"
        }
        $destino = Join-Path $pastaSaida $arquivo.Destino
        Copy-Item $origem $destino -Force
        $tamanho = [math]::Round((Get-Item $destino).Length / 1MB, 1)
        Write-Host ("  {0} ({1} MB)" -f $arquivo.Destino, $tamanho) -ForegroundColor Green
        $hash = (Get-FileHash $destino -Algorithm SHA256).Hash.ToLower()
        Write-Host ("  SHA-256: {0}" -f $hash) -ForegroundColor DarkGray
    }

    Write-Host ''
    Write-Host "APKs prontos em: $pastaSaida" -ForegroundColor Cyan
}
catch {
    $modo = if ($Universal) { 'universal' } else { 'por arquitetura' }
    $conteudo = @(
        "Falha ao gerar os APKs ($modo)"
        "Data: $(Get-Date -Format 'dd/MM/yyyy HH:mm:ss')"
        ''
        'Erro:'
        ($_ | Out-String)
        ''
        'Saída completa do Flutter:'
        $script:ultimaSaidaFlutter
    )
    Set-Content -Path $arquivoErro -Value $conteudo -Encoding UTF8

    Write-Host ''
    Write-Host "Erro: $($_.Exception.Message)" -ForegroundColor Red
    Write-Host "Relatório salvo em: $arquivoErro" -ForegroundColor Yellow
    exit 1
}