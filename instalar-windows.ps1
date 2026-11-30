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
    # Idioma de los mensajes: $env:CHAOS_LANG = es|en; si no, se pregunta (por defecto, el de Windows)
    $Lang = $env:CHAOS_LANG
    if ($Lang -ne 'es' -and $Lang -ne 'en') {
        $Lang = if ((Get-Culture).TwoLetterISOLanguageName -eq 'es') { 'es' } else { 'en' }
        if ($env:CHAOS_SI -ne '1' -and -not $env:CHAOS_WSL_USER) {
            $defN = if ($Lang -eq 'es') { '1' } else { '2' }
            Write-Host "Idioma / Language:"
            Write-Host "  1) Espanol"
            Write-Host "  2) English"
            $r = (Read-Host "Elige / Choose [$defN]").Trim()
            if ($r -eq '1') { $Lang = 'es' } elseif ($r -eq '2') { $Lang = 'en' }
        }
    }
    function T($es, $en) { if ($Lang -eq 'en') { $en } else { $es } }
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

    Paso (T "Chaos Lab - instalador para Windows" "Chaos Lab - installer for Windows")
    $admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
        [Security.Principal.WindowsBuiltInRole]::Administrator)
    if (-not $admin) {
        Falla (T "Hace falta PowerShell como ADMINISTRADOR: clic derecho en Inicio > Terminal (Administrador), y vuelve a pegar la linea." "PowerShell must run as ADMINISTRATOR: right-click Start > Terminal (Admin), and paste the line again.")
        return
    }
    # Si se elevo con OTRA cuenta (usuario estandar + clave de un administrador), todo se instalaria en esa otra cuenta
    $consola = (Get-CimInstance Win32_ComputerSystem).UserName
    $yo = [Security.Principal.WindowsIdentity]::GetCurrent().Name
    if ($consola -and $consola -ine $yo) {   # -ine: el dominio sale en mayusculas o minusculas segun quien lo diga
        Aviso (T "Esta PowerShell es de '$yo', pero en el escritorio esta '$consola'." "This PowerShell belongs to '$yo', but '$consola' is signed in on the desktop.")
        Aviso (T "Chaos Lab (Ubuntu, acceso directo) quedaria en la cuenta '$yo'. Lo normal es que tu propia cuenta sea administradora." "Chaos Lab (Ubuntu, shortcut) would end up in the '$yo' account. Normally your own account should be an administrator.")
        if ((Read-Host (T "    Seguir igualmente? (s/N)" "    Continue anyway? (y/N)")).Trim() -notmatch $(if ($Lang -eq 'en') { '^[yY]' } else { '^[sS]' })) { return }
    }
    $build = [Environment]::OSVersion.Version.Build
    if ($build -lt 19041) {
        Falla (T "Tu Windows (compilacion $build) es demasiado antiguo para WSL2. Hace falta Windows 10 2004 (19041) o Windows 11." "Your Windows (build $build) is too old for WSL2. You need Windows 10 2004 (19041) or Windows 11.")
        return
    }

    # --- 1. WSL ---
    Paso (T "1/4 Subsistema de Windows para Linux (WSL2)" "1/4 Windows Subsystem for Linux (WSL2)")
    $wslApp = Get-AppxPackage -Name MicrosoftCorporationII.WindowsSubsystemForLinux -ErrorAction SilentlyContinue
    $wslFeat = (Get-WindowsOptionalFeature -Online -FeatureName Microsoft-Windows-Subsystem-Linux).State -eq 'Enabled'
    $vmpFeat = (Get-WindowsOptionalFeature -Online -FeatureName VirtualMachinePlatform).State -eq 'Enabled'
    if (-not $wslApp -or -not $vmpFeat) {
        Aviso (T "WSL no esta instalado. Lo instalo junto con $Distro (descarga de unos cientos de MB)." "WSL is not installed. Installing it together with $Distro (a download of a few hundred MB).")
        # se apunta antes de instalar: si algo falla a medias, sigue constando. Solo lo que NO estaba.
        if (-not $wslApp) { Apunta 'wsl=1' }
        if (-not $vmpFeat) { Apunta 'vmp=1' }
        Apunta "distro=$Distro"
        wsl.exe --install -d $Distro --no-launch
        if ($LASTEXITCODE -ne 0) {
            Falla (T "La instalacion de WSL fallo (codigo $LASTEXITCODE). Si habla de virtualizacion, activala en la BIOS/UEFI (Intel VT-x o AMD-V)." "WSL installation failed (code $LASTEXITCODE). If it mentions virtualization, enable it in the BIOS/UEFI (Intel VT-x or AMD-V).")
            return
        }
        Write-Host ""
        Aviso (T "REINICIA WINDOWS ahora. Despues abre otra vez PowerShell como administrador y pega la MISMA linea: seguira desde aqui." "RESTART WINDOWS now. Then open PowerShell as administrator again and paste the SAME line: it will continue from here.")
        return
    }
    $wslStatus = (wsl.exe --status 2>&1 | Out-String)   # ojo: PowerShell no distingue $estado de $Estado
    if ($wslStatus -match 'virtualiz') {
        Falla (T "WSL2 aun no puede arrancar: falta la virtualizacion." "WSL2 cannot start yet: virtualization is missing.")
        Aviso (T "Si acabas de instalar WSL: REINICIA WINDOWS y vuelve a pegar la linea." "If you just installed WSL: RESTART WINDOWS and paste the line again.")
        Aviso (T "Si ya reiniciaste: activa la virtualizacion en la BIOS/UEFI (Intel VT-x o AMD-V). En una maquina virtual, la virtualizacion anidada (VMware: 'Virtualize Intel VT-x/EPT'; Hyper-V: Set-VMProcessor -ExposeVirtualizationExtensions)." "If you already restarted: enable virtualization in the BIOS/UEFI (Intel VT-x or AMD-V). In a virtual machine, enable nested virtualization (VMware: 'Virtualize Intel VT-x/EPT'; Hyper-V: Set-VMProcessor -ExposeVirtualizationExtensions).")
        return
    }
    Ok (T "WSL instalado$(if ($wslApp) { " (version $($wslApp.Version))" })" "WSL installed$(if ($wslApp) { " (version $($wslApp.Version))" })")
    wsl.exe --set-default-version 2 | Out-Null

    # --- 2. Ubuntu ---
    Paso "2/4 $Distro"
    $distros = @(wsl.exe -l -q 2>$null | ForEach-Object { $_.Trim([char]0, ' ') } | Where-Object { $_ })
    if ($distros -notcontains $Distro) {
        Aviso (T "Instalo $Distro (descarga de unos cientos de MB)..." "Installing $Distro (a download of a few hundred MB)...")
        Apunta "distro=$Distro"
        wsl.exe --install -d $Distro --no-launch
        $distros = @(wsl.exe -l -q 2>$null | ForEach-Object { $_.Trim([char]0, ' ') } | Where-Object { $_ })
        if ($distros -notcontains $Distro) {
            Falla (T "$Distro no aparece instalado. Si WSL pidio reiniciar, reinicia y vuelve a pegar la linea." "$Distro does not appear as installed. If WSL asked for a restart, restart and paste the line again.")
            return
        }
    }
    $patron = '^\*?\s*' + [regex]::Escape($Distro) + '\s+\S+\s+1\s*$'
    if (@(wsl.exe -l -v) | Where-Object { $_.Trim([char]0) -match $patron }) {
        Aviso (T "Pasando $Distro a WSL2..." "Converting $Distro to WSL2...")
        wsl.exe --set-version $Distro 2
        if ($LASTEXITCODE -ne 0) { Falla (T "No se pudo pasar $Distro a WSL2. Comprueba que la virtualizacion esta activada en la BIOS/UEFI." "Could not convert $Distro to WSL2. Check that virtualization is enabled in the BIOS/UEFI."); return }
    }
    # Usuario de Linux: lo creamos nosotros (sin la pantalla de alta de Ubuntu, que obliga a escribir exit)
    $usuario = (wsl.exe -d $Distro -- whoami 2>$null | Out-String).Trim()
    if (-not $usuario -or $usuario -eq 'root') {
        Write-Host ""
        Aviso (T "Ahora creamos tu usuario de Linux (dentro de Ubuntu; no tiene que ser el de Windows)." "Now we create your Linux user (inside Ubuntu; it does not have to match your Windows one).")
        do {
            $u = if ($env:CHAOS_WSL_USER) { $env:CHAOS_WSL_USER } else { (Read-Host (T "    Nombre de usuario (minusculas, sin espacios ni tildes, p. ej. ana)" "    Username (lowercase, no spaces or accents, e.g. ana)")).Trim() }
            $valido = $u -cmatch '^[a-z_][a-z0-9_-]{0,31}$'
            if (-not $valido) { Falla (T "Nombre no valido: solo minusculas, numeros, - y _, empezando por letra." "Invalid name: lowercase letters, digits, - and _ only, starting with a letter."); $env:CHAOS_WSL_USER = $null }
        } until ($valido)
        do {
            if ($env:CHAOS_WSL_PASS) { $p1 = $env:CHAOS_WSL_PASS; $p2 = $p1 } else {
                $s1 = Read-Host (T "    Contrasena (no se ve al escribir; apuntala)" "    Password (hidden while typing; write it down)") -AsSecureString
                $s2 = Read-Host (T "    Repite la contrasena" "    Repeat the password") -AsSecureString
                $p1 = [Runtime.InteropServices.Marshal]::PtrToStringAuto([Runtime.InteropServices.Marshal]::SecureStringToBSTR($s1))
                $p2 = [Runtime.InteropServices.Marshal]::PtrToStringAuto([Runtime.InteropServices.Marshal]::SecureStringToBSTR($s2))
            }
            $ok = ($p1 -and $p1 -ceq $p2)
            if (-not $ok) { Falla (T "Las contrasenas no coinciden o estan vacias. Otra vez." "The passwords do not match or are empty. Try again.") }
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
        if ($rc -ne 0) { Falla (T "No se pudo crear el usuario $u (codigo $rc)." "Could not create user $u (code $rc)."); return }
        wsl.exe --terminate $Distro | Out-Null
        $usuario = (wsl.exe -d $Distro -- whoami 2>$null | Out-String).Trim()
        if ($usuario -ne $u) { Falla (T "El usuario por defecto de $Distro es '$usuario', no '$u'. Vuelve a pegar la linea." "The default user of $Distro is '$usuario', not '$u'. Paste the line again."); return }
    }
    Ok (T "$Distro listo, usuario de Linux: $usuario" "$Distro ready, Linux user: $usuario")

    # --- 3. Chaos Lab dentro de Ubuntu ---
    Paso (T "3/4 Chaos Lab dentro de Ubuntu (Docker, Python y el codigo). Tarda unos minutos." "3/4 Chaos Lab inside Ubuntu (Docker, Python and the code). Takes a few minutes.")
    # sudo sin contrasena SOLO durante la instalacion; se quita al acabar pase lo que pase
    $sudoers = '/etc/sudoers.d/90-chaoslab-instalar'
    EnRoot "echo '$usuario ALL=(ALL) NOPASSWD:ALL' > $sudoers && chmod 440 $sudoers"
    if ($LASTEXITCODE -ne 0) { Falla (T "No pude preparar sudo dentro de $Distro (codigo $LASTEXITCODE)." "Could not set up sudo inside $Distro (code $LASTEXITCODE)."); return }
    $cmd = "curl -fsSL '$Raw/instalar.sh' | CHAOS_RAMA='$Rama' CHAOS_LANG='$Lang' bash -s -- --windows"
    try {
        for ($i = 1; $i -le 2; $i++) {
            wsl.exe -d $Distro --cd ~ -- bash -lc $cmd
            $rc = $LASTEXITCODE
            if ($rc -eq 42 -and $i -eq 1) {
                Aviso (T "Reinicio $Distro para activar systemd y repito..." "Restarting $Distro to enable systemd and retrying...")
                wsl.exe --terminate $Distro | Out-Null
                continue
            }
            break
        }
    } finally {
        wsl.exe -d $Distro -u root -- rm -f $sudoers
    }
    if ($rc -ne 0) {
        Falla (T "La instalacion dentro de Ubuntu fallo (codigo $rc). Lee el mensaje de arriba y vuelve a pegar la linea." "The installation inside Ubuntu failed (code $rc). Read the message above and paste the line again.")
        return
    }

    # --- 4. Acceso directo ---
    Paso (T "4/4 Acceso directo en el escritorio" "4/4 Desktop shortcut")
    $lnk = Join-Path ([Environment]::GetFolderPath('Desktop')) 'Chaos Lab.lnk'
    $sh = New-Object -ComObject WScript.Shell
    $a = $sh.CreateShortcut($lnk)
    $a.TargetPath = "$env:WINDIR\System32\wsl.exe"
    $a.Arguments = "-d $Distro --cd ~ -- bash -lc `"~/chaos-lab/arrancar.sh --seguir`""
    $a.Description = 'Chaos Lab: arranca el laboratorio y abre el navegador'
    $a.Save()
    Apunta "acceso=$lnk"
    Ok (T "Creado: $lnk" "Created: $lnk")

    Write-Host ""
    Ok (T "Instalacion terminada. Arranco Chaos Lab AQUI MISMO: la primera vez descarga las imagenes y tarda un rato (unos 3,5 GB)." "Installation finished. Starting Chaos Lab RIGHT HERE: the first time it downloads the images and takes a while (about 3.5 GB).")
    Write-Host (T "    Cuando este listo se abre el navegador. Deja abierta esta ventana mientras practiques" "    The browser opens when it is ready. Keep this window open while you practice")
    Write-Host (T "    (si la cierras, WSL apaga Linux y el laboratorio se para). Ctrl+C para pararlo." "    (if you close it, WSL shuts down Linux and the lab stops). Press Ctrl+C to stop it.")
    Write-Host (T "    Otro dia: doble clic en 'Chaos Lab' del escritorio. La web es http://127.0.0.1:7820/" "    Another day: double-click 'Chaos Lab' on the desktop. The web page is http://127.0.0.1:7820/")
    Write-Host ""
    $cmdArr = "CHAOS_LANG=$Lang ~/chaos-lab/arrancar.sh --seguir"
    wsl.exe -d $Distro --cd ~ -- bash -lc $cmdArr
}
