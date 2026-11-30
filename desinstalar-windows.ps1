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
        $r = (Read-Host "$t $(T 'Escribe SI para confirmar' 'Type YES to confirm')").Trim()
        if ($Lang -eq 'en') { return ($r -ieq 'yes' -or $r -ieq 'y') }
        return ($r -ieq 'si' -or $r -ieq 's')
    }

    Paso (T "Chaos Lab - desinstalador para Windows" "Chaos Lab - uninstaller for Windows")
    $admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
        [Security.Principal.WindowsBuiltInRole]::Administrator)
    if (-not $admin) {
        Falla (T "Hace falta PowerShell como ADMINISTRADOR: clic derecho en Inicio > Terminal (Administrador), y vuelve a pegar la linea." "PowerShell must run as ADMINISTRATOR: right-click Start > Terminal (Admin), and paste the line again.")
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
        Aviso (T "No encuentro el registro del instalador ($Estado)." "Cannot find the installer record ($Estado).")
        if ($hayDistro) {
            $distroNuestra = Pregunta (T "  Creaste $Distro SOLO para Chaos Lab? Si es asi se borra entero (con todo lo que tenga dentro); si no, solo se quita Chaos Lab de dentro." "  Did you create $Distro ONLY for Chaos Lab? If so it is deleted entirely (with everything inside); if not, only Chaos Lab is removed from inside.")
        }
    }

    Write-Host ""
    Write-Host (T "Se va a quitar:" "This will remove:")
    if ($hayDistro -and $distroNuestra) { Write-Host (T "  - $Distro ENTERO (wsl --unregister): Chaos Lab, Docker, imagenes y cualquier fichero tuyo dentro de ese Ubuntu" "  - ALL of $Distro (wsl --unregister): Chaos Lab, Docker, images and any file of yours inside that Ubuntu") }
    elseif ($hayDistro) { Write-Host (T "  - Chaos Lab de dentro de $Distro (el resto de ese Ubuntu se queda)" "  - Chaos Lab from inside $Distro (the rest of that Ubuntu stays)") }
    else { Write-Host (T "  - ($Distro no esta instalado: nada que quitar dentro de WSL)" "  - ($Distro is not installed: nothing to remove inside WSL)") }
    if (Test-Path $lnk) { Write-Host (T "  - El acceso directo: $lnk" "  - The shortcut: $lnk") }
    if ($wslNuestro -and $hayWsl) { Write-Host (T "  - Opcional (se pregunta aparte): WSL, que lo instalo Chaos Lab" "  - Optional (asked separately): WSL, which Chaos Lab installed") }
    Write-Host ""
    if (-not (Pregunta (T "Seguro?" "Are you sure?"))) { Write-Host (T "Cancelado. No se ha tocado nada." "Cancelled. Nothing was touched."); return }

    if ($hayDistro) {
        if ($distroNuestra) {
            Paso (T "Borrando $Distro" "Deleting $Distro")
            wsl.exe --terminate $Distro 2>$null | Out-Null
            wsl.exe --unregister $Distro
            if ($LASTEXITCODE -eq 0) { Ok (T "$Distro borrado" "$Distro deleted") } else { Falla (T "wsl --unregister fallo (codigo $LASTEXITCODE)" "wsl --unregister failed (code $LASTEXITCODE)") }
        } else {
            Paso (T "Quitando Chaos Lab de dentro de $Distro" "Removing Chaos Lab from inside $Distro")
            # sudo sin contrasena solo mientras dura (desinstalar.sh puede quitar paquetes y grupos)
            $sudoers = '/etc/sudoers.d/90-chaoslab-instalar'
            $usuario = (wsl.exe -d $Distro -- whoami 2>$null | Out-String).Trim()
            EnRoot "echo '$usuario ALL=(ALL) NOPASSWD:ALL' > $sudoers && chmod 440 $sudoers"
            try {
                wsl.exe -d $Distro --cd ~ -- bash -lc "curl -fsSL '$Raw/desinstalar.sh' | CHAOS_LANG='$Lang' bash -s -- --si"
                $rc = $LASTEXITCODE
            } finally {
                wsl.exe -d $Distro -u root -- rm -f $sudoers
            }
            if ($rc -eq 0) { Ok (T "Chaos Lab quitado de $Distro" "Chaos Lab removed from $Distro") } else { Falla (T "desinstalar.sh fallo (codigo $rc)" "desinstalar.sh failed (code $rc)") }
        }
    }

    if (Test-Path $lnk) { Remove-Item $lnk -Force; Ok (T "Acceso directo borrado" "Shortcut deleted") }

    if ($wslNuestro -and $hayWsl) {
        $otras = @(wsl.exe -l -q 2>$null | ForEach-Object { $_.Trim([char]0, ' ') } | Where-Object { $_ })
        if ($otras.Count -gt 0) {
            Aviso (T "Dejo WSL instalado: aun tienes otras distribuciones ($($otras -join ', '))." "Leaving WSL installed: you still have other distributions ($($otras -join ', ')).")
        } elseif (Pregunta (T "Quitar tambien WSL (lo instalo Chaos Lab y ya no tiene distribuciones)?" "Remove WSL too (Chaos Lab installed it and it has no distributions left)?")) {
            Paso (T "Quitando WSL" "Removing WSL")
            wsl.exe --uninstall
            # La Plataforma de maquina virtual solo se desactiva si la activo Chaos Lab (la usan Hyper-V, Sandbox, emuladores...)
            if ((Valor 'vmp') -eq '1') {
                Disable-WindowsOptionalFeature -Online -FeatureName VirtualMachinePlatform -NoRestart -ErrorAction SilentlyContinue | Out-Null
            }
            Ok (T "WSL quitado. Reinicia Windows para terminar." "WSL removed. Restart Windows to finish.")
        }
    }

    Remove-Item (Split-Path $Estado) -Recurse -Force -ErrorAction SilentlyContinue
    Write-Host ""
    Ok (T "Chaos Lab desinstalado." "Chaos Lab uninstalled.")
}
