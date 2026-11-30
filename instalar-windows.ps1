# Chaos Lab - instalador para Windows 10 (2004+) y Windows 11: WSL2 + Ubuntu 24.04 + Chaos Lab dentro.
# Uso: abre PowerShell COMO ADMINISTRADOR y pega:
#   irm https://raw.githubusercontent.com/vladimircarpiomorales/chaos-lab/main/instalar-windows.ps1 | iex
# Se puede lanzar las veces que haga falta: cada vez sigue desde donde se quedo.
#   1. Si falta WSL, lo instala con Ubuntu 24.04 y pide reiniciar Windows.
#   2. Si falta Ubuntu, lo instala y crea tu usuario de Linux (te pide nombre y contrasena aqui mismo).
#   3. Dentro de Ubuntu ejecuta instalar.sh (Docker, Python, codigo en ~/chaos-lab).
#   4. Crea el acceso directo "Chaos Lab" en el escritorio y lo abre.
# Variables opcionales: $env:CHAOS_DISTRO (Ubuntu-24.04), $env:CHAOS_RAMA (main).
# Solo ASCII a proposito: PowerShell 5.1 lee mal las tildes de un .ps1 sin BOM.

& {
    # Continue y no Stop: en PowerShell 5.1, con Stop, cualquier linea que wsl.exe escriba en stderr
    # (con 2>&1 o 2>$null) aborta el script. Los fallos se miran con $LASTEXITCODE.
    $ErrorActionPreference = 'Continue'
    $Distro = if ($env:CHAOS_DISTRO) { $env:CHAOS_DISTRO } else { 'Ubuntu-24.04' }
    $Rama = if ($env:CHAOS_RAMA) { $env:CHAOS_RAMA } else { 'main' }
    $Raw = "https://raw.githubusercontent.com/vladimircarpiomorales/chaos-lab/$Rama"
    $env:WSL_UTF8 = '1'   # que wsl.exe -l no responda en UTF-16
    # Lo que instala este script queda apuntado; desinstalar-windows.ps1 solo quita eso
    $Estado = Join-Path $env:LOCALAPPDATA 'ChaosLab\instalado.txt'
    function Apunta($linea) {
        New-Item -ItemType Directory -Force -Path (Split-Path $Estado) | Out-Null
        if (-not ((Test-Path $Estado) -and @(Get-Content $Estado) -contains $linea)) { Add-Content -Path $Estado -Value $linea -Encoding ascii }
    }

    function Paso($t)  { Write-Host "`n==> $t" -ForegroundColor Cyan }
    function Ok($t)    { Write-Host "OK  $t" -ForegroundColor Green }
    function Aviso($t) { Write-Host "!!  $t" -ForegroundColor Yellow }
    function Falla($t) { Write-Host "XX  $t" -ForegroundColor Red }
    # Ejecuta un script bash como root dentro de la distro. Va en base64 porque PowerShell 5.1
    # rompe las comillas dobles de los argumentos de programas externos como wsl.exe.
    function EnRoot($script) {
        $b64 = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes(($script -replace "`r", '')))
        wsl.exe -d $Distro -u root -- bash -c "echo $b64 | base64 -d | bash"
    }

    Paso "Chaos Lab - instalador para Windows"
    $admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
        [Security.Principal.WindowsBuiltInRole]::Administrator)
    if (-not $admin) {
        Falla "Hace falta PowerShell como ADMINISTRADOR: clic derecho en Inicio > Terminal (Administrador), y vuelve a pegar la linea."
        return
    }
    # Si se elevo con OTRA cuenta (usuario estandar + clave de un administrador), todo se instalaria en esa otra cuenta
    $consola = (Get-CimInstance Win32_ComputerSystem).UserName
    $yo = [Security.Principal.WindowsIdentity]::GetCurrent().Name
    if ($consola -and $consola -ine $yo) {   # -ine: el dominio sale en mayusculas o minusculas segun quien lo diga
        Aviso "Esta PowerShell es de '$yo', pero en el escritorio esta '$consola'."
        Aviso "Chaos Lab (Ubuntu, acceso directo) quedaria en la cuenta '$yo'. Lo normal es que tu propia cuenta sea administradora."
        if ((Read-Host "    Seguir igualmente? (s/N)").Trim() -notmatch '^[sS]') { return }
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
        # se apunta antes de instalar: si algo falla a medias, sigue constando. Solo lo que NO estaba.
        if (-not $wslApp) { Apunta 'wsl=1' }
        if (-not $vmpFeat) { Apunta 'vmp=1' }
        Apunta "distro=$Distro"
        wsl.exe --install -d $Distro --no-launch
        if ($LASTEXITCODE -ne 0) {
            Falla "La instalacion de WSL fallo (codigo $LASTEXITCODE). Si habla de virtualizacion, activala en la BIOS/UEFI (Intel VT-x o AMD-V)."
            return
        }
        Write-Host ""
        Aviso "REINICIA WINDOWS ahora. Despues abre otra vez PowerShell como administrador y pega la MISMA linea: seguira desde aqui."
        return
    }
    $wslStatus = (wsl.exe --status 2>&1 | Out-String)   # ojo: PowerShell no distingue $estado de $Estado
    if ($wslStatus -match 'virtualiz') {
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
        Aviso "Instalo $Distro (descarga de unos cientos de MB)..."
        Apunta "distro=$Distro"
        wsl.exe --install -d $Distro --no-launch
        $distros = @(wsl.exe -l -q 2>$null | ForEach-Object { $_.Trim([char]0, ' ') } | Where-Object { $_ })
        if ($distros -notcontains $Distro) {
            Falla "$Distro no aparece instalado. Si WSL pidio reiniciar, reinicia y vuelve a pegar la linea."
            return
        }
    }
    $patron = '^\*?\s*' + [regex]::Escape($Distro) + '\s+\S+\s+1\s*$'
    if (@(wsl.exe -l -v) | Where-Object { $_.Trim([char]0) -match $patron }) {
        Aviso "Pasando $Distro a WSL2..."
        wsl.exe --set-version $Distro 2
        if ($LASTEXITCODE -ne 0) { Falla "No se pudo pasar $Distro a WSL2. Comprueba que la virtualizacion esta activada en la BIOS/UEFI."; return }
    }
    # Usuario de Linux: lo creamos nosotros (sin la pantalla de alta de Ubuntu, que obliga a escribir exit)
    $usuario = (wsl.exe -d $Distro -- whoami 2>$null | Out-String).Trim()
    if (-not $usuario -or $usuario -eq 'root') {
        Write-Host ""
        Aviso "Ahora creamos tu usuario de Linux (dentro de Ubuntu; no tiene que ser el de Windows)."
        do {
            $u = if ($env:CHAOS_WSL_USER) { $env:CHAOS_WSL_USER } else { (Read-Host "    Nombre de usuario (minusculas, sin espacios ni tildes, p. ej. ana)").Trim() }
            $valido = $u -cmatch '^[a-z_][a-z0-9_-]{0,31}$'
            if (-not $valido) { Falla "Nombre no valido: solo minusculas, numeros, - y _, empezando por letra."; $env:CHAOS_WSL_USER = $null }
        } until ($valido)
        do {
            if ($env:CHAOS_WSL_PASS) { $p1 = $env:CHAOS_WSL_PASS; $p2 = $p1 } else {
                $s1 = Read-Host "    Contrasena (no se ve al escribir; apuntala)" -AsSecureString
                $s2 = Read-Host "    Repite la contrasena" -AsSecureString
                $p1 = [Runtime.InteropServices.Marshal]::PtrToStringAuto([Runtime.InteropServices.Marshal]::SecureStringToBSTR($s1))
                $p2 = [Runtime.InteropServices.Marshal]::PtrToStringAuto([Runtime.InteropServices.Marshal]::SecureStringToBSTR($s2))
            }
            $ok = ($p1 -and $p1 -ceq $p2)
            if (-not $ok) { Falla "Las contrasenas no coinciden o estan vacias. Otra vez." }
        } until ($ok)
        # La contrasena viaja por variable de entorno (WSLENV), no por la linea de ordenes
        $env:CHAOS_U = $u; $env:CHAOS_P = $p1; $env:WSLENV = 'CHAOS_U/u:CHAOS_P/u'
        EnRoot @'
set -e
id "$CHAOS_U" >/dev/null 2>&1 || useradd -m -s /bin/bash -G sudo "$CHAOS_U"
printf '%s:%s\n' "$CHAOS_U" "$CHAOS_P" | chpasswd
grep -q '^\[user\]' /etc/wsl.conf 2>/dev/null || printf '\n[user]\ndefault=%s\n' "$CHAOS_U" >> /etc/wsl.conf
'@
        $rc = $LASTEXITCODE
        Remove-Item Env:CHAOS_P, Env:CHAOS_U, Env:WSLENV -ErrorAction SilentlyContinue
        $p1 = $p2 = $null
        if ($rc -ne 0) { Falla "No se pudo crear el usuario $u (codigo $rc)."; return }
        wsl.exe --terminate $Distro | Out-Null
        $usuario = (wsl.exe -d $Distro -- whoami 2>$null | Out-String).Trim()
        if ($usuario -ne $u) { Falla "El usuario por defecto de $Distro es '$usuario', no '$u'. Vuelve a pegar la linea."; return }
    }
    Ok "$Distro listo, usuario de Linux: $usuario"

    # --- 3. Chaos Lab dentro de Ubuntu ---
    Paso "3/4 Chaos Lab dentro de Ubuntu (Docker, Python y el codigo). Tarda unos minutos."
    # sudo sin contrasena SOLO durante la instalacion; se quita al acabar pase lo que pase
    $sudoers = '/etc/sudoers.d/90-chaoslab-instalar'
    EnRoot "echo '$usuario ALL=(ALL) NOPASSWD:ALL' > $sudoers && chmod 440 $sudoers"
    if ($LASTEXITCODE -ne 0) { Falla "No pude preparar sudo dentro de $Distro (codigo $LASTEXITCODE)."; return }
    $cmd = "curl -fsSL '$Raw/instalar.sh' | CHAOS_RAMA='$Rama' bash -s -- --windows"
    try {
        for ($i = 1; $i -le 2; $i++) {
            wsl.exe -d $Distro --cd ~ -- bash -lc $cmd
            $rc = $LASTEXITCODE
            if ($rc -eq 42 -and $i -eq 1) {
                Aviso "Reinicio $Distro para activar systemd y repito..."
                wsl.exe --terminate $Distro | Out-Null
                continue
            }
            break
        }
    } finally {
        wsl.exe -d $Distro -u root -- rm -f $sudoers
    }
    if ($rc -ne 0) {
        Falla "La instalacion dentro de Ubuntu fallo (codigo $rc). Lee el mensaje de arriba y vuelve a pegar la linea."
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
    Apunta "acceso=$lnk"
    Ok "Creado: $lnk"

    Write-Host ""
    Ok "Instalacion terminada. Arranco Chaos Lab AQUI MISMO: la primera vez construye las imagenes y tarda bastante (unos 3,5 GB)."
    Write-Host "    Cuando este listo se abre el navegador. Deja abierta esta ventana mientras practiques"
    Write-Host "    (si la cierras, WSL apaga Linux y el laboratorio se para). Ctrl+C para pararlo."
    Write-Host "    Otro dia: doble clic en 'Chaos Lab' del escritorio. La web es http://127.0.0.1:7820/"
    Write-Host ""
    wsl.exe -d $Distro --cd ~ -- bash -lc "~/chaos-lab/arrancar.sh --seguir"
}
