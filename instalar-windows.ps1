# Chaos Lab - instalador para Windows 10 (2004+) y Windows 11: WSL2 + Ubuntu 24.04 + Chaos Lab dentro.
# Uso: abre PowerShell COMO ADMINISTRADOR y pega:
#   irm https://raw.githubusercontent.com/vladimircarpiomorales/chaos-lab/main/instalar-windows.ps1 | iex
# Se puede lanzar las veces que haga falta: cada vez sigue desde donde se quedo.
#   1. Si falta WSL, lo instala con Ubuntu 24.04 y pide reiniciar Windows.
#   2. Si falta Ubuntu, lo instala y te pide crear tu usuario de Linux.
#   3. Dentro de Ubuntu ejecuta instalar.sh (Docker, Python, codigo en ~/chaos-lab).
#   4. Crea el acceso directo "Chaos Lab" en el escritorio y lo abre.
# Variables opcionales: $env:CHAOS_DISTRO (Ubuntu-24.04), $env:CHAOS_RAMA (main).
# Solo ASCII a proposito: PowerShell 5.1 lee mal las tildes de un .ps1 sin BOM.

& {
    $ErrorActionPreference = 'Stop'
    $Distro = if ($env:CHAOS_DISTRO) { $env:CHAOS_DISTRO } else { 'Ubuntu-24.04' }
    $Rama = if ($env:CHAOS_RAMA) { $env:CHAOS_RAMA } else { 'main' }
    $Raw = "https://raw.githubusercontent.com/vladimircarpiomorales/chaos-lab/$Rama"
    $env:WSL_UTF8 = '1'   # que wsl.exe -l no responda en UTF-16

    function Paso($t)  { Write-Host "`n==> $t" -ForegroundColor Cyan }
    function Ok($t)    { Write-Host "OK  $t" -ForegroundColor Green }
    function Aviso($t) { Write-Host "!!  $t" -ForegroundColor Yellow }
    function Falla($t) { Write-Host "XX  $t" -ForegroundColor Red }

    Paso "Chaos Lab - instalador para Windows"
    $admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
        [Security.Principal.WindowsBuiltInRole]::Administrator)
    if (-not $admin) {
        Falla "Hace falta PowerShell como ADMINISTRADOR: clic derecho en Inicio > Terminal (Administrador), y vuelve a pegar la linea."
        return
    }
    $build = [Environment]::OSVersion.Version.Build
    if ($build -lt 19041) {
        Falla "Tu Windows (compilacion $build) es demasiado antiguo para WSL2. Hace falta Windows 10 2004 (19041) o Windows 11."
        return
    }

    # --- 1. WSL ---
    Paso "1/4 Subsistema de Windows para Linux (WSL2)"
    $wslApp = Get-AppxPackage -Name MicrosoftCorporationII.WindowsSubsystemForLinux -ErrorAction SilentlyContinue
    $wslFeat = (Get-WindowsOptionalFeature -Online -FeatureName Microsoft-Windows-Subsystem-Linux).State -eq 'Enabled'
    $vmpFeat = (Get-WindowsOptionalFeature -Online -FeatureName VirtualMachinePlatform).State -eq 'Enabled'
    if (-not $wslApp -or -not $vmpFeat) {
        Aviso "WSL no esta instalado. Lo instalo junto con $Distro (descarga de unos cientos de MB)."
        wsl.exe --install -d $Distro --no-launch
        if ($LASTEXITCODE -ne 0) {
            Falla "La instalacion de WSL fallo (codigo $LASTEXITCODE). Si habla de virtualizacion, activala en la BIOS/UEFI (Intel VT-x o AMD-V)."
            return
        }
        Write-Host ""
        Aviso "REINICIA WINDOWS ahora. Despues abre otra vez PowerShell como administrador y pega la MISMA linea: seguira desde aqui."
        return
    }
    $estado = (wsl.exe --status 2>&1 | Out-String)
    if ($estado -match 'virtualiz') {
        Falla "WSL2 aun no puede arrancar: falta la virtualizacion."
        Aviso "Si acabas de instalar WSL: REINICIA WINDOWS y vuelve a pegar la linea."
        Aviso "Si ya reiniciaste: activa la virtualizacion en la BIOS/UEFI (Intel VT-x o AMD-V). En una maquina virtual, la virtualizacion anidada (VMware: 'Virtualize Intel VT-x/EPT'; Hyper-V: Set-VMProcessor -ExposeVirtualizationExtensions)."
        return
    }
    Ok "WSL instalado$(if ($wslApp) { " (version $($wslApp.Version))" })"
    wsl.exe --set-default-version 2 | Out-Null

    # --- 2. Ubuntu ---
    Paso "2/4 $Distro"
    $distros = @(wsl.exe -l -q 2>$null | ForEach-Object { $_.Trim([char]0, ' ') } | Where-Object { $_ })
    if ($distros -notcontains $Distro) {
        Aviso "Instalo $Distro. Al terminar te pedira un USUARIO de Linux (minusculas, sin espacios) y una CONTRASENA (al escribirla no se ve; apuntala, la pedira sudo)."
        Aviso "Cuando veas el prompt de Ubuntu (usuario@PC:~$) escribe  exit  y pulsa Enter para que el instalador siga."
        wsl.exe --install -d $Distro
        $distros = @(wsl.exe -l -q 2>$null | ForEach-Object { $_.Trim([char]0, ' ') } | Where-Object { $_ })
        if ($distros -notcontains $Distro) {
            Falla "$Distro no aparece instalado. Si WSL pidio reiniciar, reinicia y vuelve a pegar la linea."
            return
        }
    }
    $usuario = (wsl.exe -d $Distro -- whoami | Out-String).Trim()
    if (-not $usuario -or $usuario -eq 'root') {
        Aviso "$Distro aun no tiene tu usuario. Se abre ahora: crea usuario y contrasena y luego escribe  exit."
        wsl.exe -d $Distro
        $usuario = (wsl.exe -d $Distro -- whoami | Out-String).Trim()
        if (-not $usuario -or $usuario -eq 'root') {
            Falla "Sigue sin usuario normal. Abre Ubuntu desde el menu Inicio, completa el alta y vuelve a pegar la linea."
            return
        }
    }
    $v = (wsl.exe -l -v | Select-String -SimpleMatch $Distro | Out-String)
    if ($v -match '\s1\s*$') { Aviso "Pasando $Distro a WSL2..."; wsl.exe --set-version $Distro 2 }
    Ok "$Distro listo, usuario de Linux: $usuario"

    # --- 3. Chaos Lab dentro de Ubuntu ---
    Paso "3/4 Chaos Lab dentro de Ubuntu (Docker, Python y el codigo). Te pedira la contrasena de Linux."
    $cmd = "curl -fsSL '$Raw/instalar.sh' | CHAOS_RAMA='$Rama' bash -s -- --windows"
    for ($i = 1; $i -le 2; $i++) {
        wsl.exe -d $Distro --cd ~ -- bash -lc $cmd
        if ($LASTEXITCODE -eq 42 -and $i -eq 1) {
            Aviso "Reinicio $Distro para activar systemd y repito..."
            wsl.exe --terminate $Distro | Out-Null
            continue
        }
        break
    }
    if ($LASTEXITCODE -ne 0) {
        Falla "La instalacion dentro de Ubuntu fallo (codigo $LASTEXITCODE). Lee el mensaje de arriba y vuelve a pegar la linea."
        return
    }

    # --- 4. Acceso directo ---
    Paso "4/4 Acceso directo en el escritorio"
    $lnk = Join-Path ([Environment]::GetFolderPath('Desktop')) 'Chaos Lab.lnk'
    $sh = New-Object -ComObject WScript.Shell
    $a = $sh.CreateShortcut($lnk)
    $a.TargetPath = "$env:WINDIR\System32\wsl.exe"
    $a.Arguments = "-d $Distro --cd ~ -- bash -lc `"~/chaos-lab/arrancar.sh --seguir`""
    $a.Description = 'Chaos Lab: arranca el laboratorio y abre el navegador'
    $a.Save()
    Ok "Creado: $lnk"

    Write-Host ""
    Ok "Instalacion terminada. Abro Chaos Lab: la primera vez construye las imagenes y tarda bastante (unos 3,5 GB)."
    Write-Host "    Deja abierta esa ventana mientras practiques (si la cierras, WSL apaga Linux y el laboratorio se para)."
    Write-Host "    Otro dia: doble clic en 'Chaos Lab' del escritorio. La web es http://127.0.0.1:7820/"
    Start-Process $lnk
}
