<#
.SYNOPSIS
Genera un repomix con SOLO los archivos que se le indican.

.DESCRIPTION
Acepta rutas relativas, fragmentos del nombre de archivo o patrones glob.
Los fragmentos se buscan entre los archivos del repo (con y sin seguimiento).
Usa repomix.focus.config.json, que deja el include vacio para que --include sea exclusivo.

.EXAMPLE
.\repomix-focus.ps1 TiendaChozas Voltereta

.EXAMPLE
.\repomix-focus.ps1 -Output repomix-chozas.xml "src/Client/TiendaChozas.client.luau" "src/Server/SistemaNPCsChozas.server.luau"

.EXAMPLE
.\repomix-focus.ps1 "**/AnimacionesExtra.luau" "**/ModelosEquipo.luau"
#>
Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"
$global:LASTEXITCODE = 0

$Output = "repomix-focus.xml"
$Files = New-Object 'System.Collections.Generic.List[string]'
$argumentos = @($args)
for ($i = 0; $i -lt $argumentos.Count; $i++) {
    $arg = [string]$argumentos[$i]
    if ($arg -eq '-Output' -and ($i + 1) -lt $argumentos.Count) {
        $Output = [string]$argumentos[$i + 1]
        $i++
    }
    elseif ($arg -like '-Output=*') {
        $Output = $arg.Substring('-Output='.Length)
    }
    else {
        $Files.Add($arg)
    }
}

Push-Location $PSScriptRoot
try {
    if ($Files.Count -eq 0) {
        throw "Uso: .\repomix-focus.ps1 <archivo|fragmento|glob> [mas...] [-Output repomix-focus.xml]"
    }

    $tracked = @(git ls-files)
    $untracked = @(git ls-files --others --exclude-standard)
    $candidatos = @(
        ($tracked + $untracked) |
            Where-Object { $_ -match '\.(lua|luau|md)$' -or $_ -eq 'default.project.json' } |
            Select-Object -Unique
    )

    $includes = New-Object 'System.Collections.Generic.List[string]'
    foreach ($f in $Files) {
        if ($f -match '[\*\?]') {
            $includes.Add($f)
            continue
        }

        $norm = $f -replace '\\', '/'
        $exactos = @($candidatos | Where-Object { $_.Equals($norm, [StringComparison]::OrdinalIgnoreCase) })
        if ($exactos.Count -gt 0) {
            $includes.Add($exactos[0])
            continue
        }

        $coincidencias = @($candidatos | Where-Object {
            $_.IndexOf($norm, [StringComparison]::OrdinalIgnoreCase) -ge 0
        })
        if ($coincidencias.Count -eq 0) {
            throw "No se encontro ningun archivo para '$f'."
        }
        if ($coincidencias.Count -gt 1) {
            throw "'$f' es ambiguo ($($coincidencias.Count) coincidencias): $($coincidencias -join ', '). Usa una ruta mas concreta o un glob."
        }
        $includes.Add($coincidencias[0])
    }

    $patrones = (@($includes) | Select-Object -Unique) -join ','
    Write-Host "Archivos incluidos: $patrones"
    & npx repomix --config repomix.focus.config.json --include $patrones --output $Output --quiet
    if ($LASTEXITCODE -ne 0) {
        throw "repomix termino con codigo $LASTEXITCODE"
    }
    Write-Host "Generado: $Output"
}
finally {
    Pop-Location
}
