# Chaos Lab - desinstalador para Windows (lo contrario de instalar-windows.ps1).
# Uso: abre PowerShell COMO ADMINISTRADOR y pega:
#   irm https://raw.githubusercontent.com/vladimircarpiomorales/chaos-lab/main/desinstalar-windows.ps1 | iex
# Quita SOLO lo que puso el instalador (lo apunta en %LOCALAPPDATA%\ChaosLab\instalado.txt):
#   - Ubuntu creado por el instalador -> se borra entero (wsl --unregister).
#   - Ubuntu que ya era tuyo          -> solo se quita Chaos Lab de dentro (desinstalar.sh).
#   - WSL instalado por el instalador -> pregunta aparte si quitarlo tambien.
#   - El acceso directo "Chaos Lab" del escritorio.
# Variables opcionales: $env:CHAOS_DISTRO (Ubuntu-24.04), $env:CHAOS_RAMA (main), $env:CHAOS_SI='1' (no preguntar).
# Solo ASCII a proposito: PowerShell 5.1 lee mal las tildes de un .ps1 sin BOM.

& {
    $ErrorActionPreference = 'Continue'
    $Rama = if ($env:CHAOS_RAMA) { $env:CHAOS_RAMA } else { 'main' }
    $Raw = "https://raw.githubusercontent.com/vladimircarpiomorales/chaos-lab/$Rama"
    $env:WSL_UTF8 = '1'
    $Estado = Join-Path $env:LOCALAPPDATA 'ChaosLab\instalado.txt'

    function Paso($t)  { Write-Host "`n==> $t" -ForegroundColor Cyan }
    function Ok($t)    { Write-Host "OK  $t" -ForegroundColor Green }
    function Aviso($t) { Write-Host "!!  $t" -ForegroundColor Yellow }
    function Falla($t) { Write-Host "XX  $t" -ForegroundColor Red }
    function EnRoot($script) {   # base64: PowerShell 5.1 rompe las comillas de los argumentos de wsl.exe
        $b64 = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes(($script -replace "`r", '')))
        wsl.exe -d $Distro -u root -- bash -c "echo $b64 | base64 -d | bash"
    }
    function Pregunta($t) {
        if ($env:CHAOS_SI -eq '1') { return $true }
        $r = (Read-Host "$t Escribe SI para confirmar").Trim()
        return ($r -ieq 'si' -or $r -ieq 's')
    }

    Paso "Chaos Lab - desinstalador para Windows"
    $admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
        [Security.Principal.WindowsBuiltInRole]::Administrator)
    if (-not $admin) {
        Falla "Hace falta PowerShell como ADMINISTRADOR: clic derecho en Inicio > Terminal (Administrador), y vuelve a pegar la linea."
        return
    }

    $lineas = if (Test-Path $Estado) { @(Get-Content $Estado) } else { @() }
    function Valor($k) { ($lineas | Where-Object { $_ -like "$k=*" } | Select-Object -Last 1) -replace "^$k=", '' }
    $Distro = if ($env:CHAOS_DISTRO) { $env:CHAOS_DISTRO } elseif (Valor 'distro') { Valor 'distro' } else { 'Ubuntu-24.04' }
    $distroNuestra = [bool](Valor 'distro')
    $wslNuestro = ((Valor 'wsl') -eq '1')
    $lnk = if (Valor 'acceso') { Valor 'acceso' } else { Join-Path ([Environment]::GetFolderPath('Desktop')) 'Chaos Lab.lnk' }

    $hayWsl = [bool](Get-AppxPackage -Name MicrosoftCorporationII.WindowsSubsystemForLinux -ErrorAction SilentlyContinue)
    $distros = if ($hayWsl) { @(wsl.exe -l -q 2>$null | ForEach-Object { $_.Trim([char]0, ' ') } | Where-Object { $_ }) } else { @() }
    $hayDistro = $distros -contains $Distro

    if (-not (Test-Path $Estado)) {
        Aviso "No encuentro el registro del instalador ($Estado)."
        if ($hayDistro) {
            $distroNuestra = Pregunta "  Creaste $Distro SOLO para Chaos Lab? Si es asi se borra entero (con todo lo que tenga dentro); si no, solo se quita Chaos Lab de dentro."
        }
    }

    Write-Host ""
    Write-Host "Se va a quitar:"
    if ($hayDistro -and $distroNuestra) { Write-Host "  - $Distro ENTERO (wsl --unregister): Chaos Lab, Docker, imagenes y cualquier fichero tuyo dentro de ese Ubuntu" }
    elseif ($hayDistro) { Write-Host "  - Chaos Lab de dentro de $Distro (el resto de ese Ubuntu se queda)" }
    else { Write-Host "  - ($Distro no esta instalado: nada que quitar dentro de WSL)" }
    if (Test-Path $lnk) { Write-Host "  - El acceso directo: $lnk" }
    if ($wslNuestro -and $hayWsl) { Write-Host "  - Opcional (se pregunta aparte): WSL, que lo instalo Chaos Lab" }
    Write-Host ""
    if (-not (Pregunta "Seguro?")) { Write-Host "Cancelado. No se ha tocado nada."; return }

    if ($hayDistro) {
        if ($distroNuestra) {
            Paso "Borrando $Distro"
            wsl.exe --terminate $Distro 2>$null | Out-Null
            wsl.exe --unregister $Distro
            if ($LASTEXITCODE -eq 0) { Ok "$Distro borrado" } else { Falla "wsl --unregister fallo (codigo $LASTEXITCODE)" }
        } else {
            Paso "Quitando Chaos Lab de dentro de $Distro"
            # sudo sin contrasena solo mientras dura (desinstalar.sh puede quitar paquetes y grupos)
            $sudoers = '/etc/sudoers.d/90-chaoslab-instalar'
            $usuario = (wsl.exe -d $Distro -- whoami 2>$null | Out-String).Trim()
            EnRoot "echo '$usuario ALL=(ALL) NOPASSWD:ALL' > $sudoers && chmod 440 $sudoers"
            try {
                wsl.exe -d $Distro --cd ~ -- bash -lc "curl -fsSL '$Raw/desinstalar.sh' | bash -s -- --si"
                $rc = $LASTEXITCODE
            } finally {
                wsl.exe -d $Distro -u root -- rm -f $sudoers
            }
            if ($rc -eq 0) { Ok "Chaos Lab quitado de $Distro" } else { Falla "desinstalar.sh fallo (codigo $rc)" }
        }
    }

    if (Test-Path $lnk) { Remove-Item $lnk -Force; Ok "Acceso directo borrado" }

    if ($wslNuestro -and $hayWsl) {
        $otras = @(wsl.exe -l -q 2>$null | ForEach-Object { $_.Trim([char]0, ' ') } | Where-Object { $_ })
        if ($otras.Count -gt 0) {
            Aviso "Dejo WSL instalado: aun tienes otras distribuciones ($($otras -join ', '))."
        } elseif (Pregunta "Quitar tambien WSL (lo instalo Chaos Lab y ya no tiene distribuciones)?") {
            Paso "Quitando WSL"
            wsl.exe --uninstall
            # La Plataforma de maquina virtual solo se desactiva si la activo Chaos Lab (la usan Hyper-V, Sandbox, emuladores...)
            if ((Valor 'vmp') -eq '1') {
                Disable-WindowsOptionalFeature -Online -FeatureName VirtualMachinePlatform -NoRestart -ErrorAction SilentlyContinue | Out-Null
            }
            Ok "WSL quitado. Reinicia Windows para terminar."
        }
    }

    Remove-Item (Split-Path $Estado) -Recurse -Force -ErrorAction SilentlyContinue
    Write-Host ""
    Ok "Chaos Lab desinstalado."
}
