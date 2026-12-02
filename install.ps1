# RustDesk for ATC: install the client, point it at our own server, set the permanent password - one command.
#
#   irm https://atcgroup.cc/rd | iex
#
# (atcgroup.cc/rd is a Cloudflare Worker serving this file, short-link/ here; the long form needs no Worker:
#  irm https://raw.githubusercontent.com/anhoev/rustdesk-setup/main/install.ps1 | iex)
#
# Paste that into Windows PowerShell on the target PC. The script
#   1. continues in an elevated 64-bit window if it is not in one (UAC prompt),
#   2. asks twice for the permanent password (hidden input), so the rest needs nobody at the keyboard,
#   3. downloads the official RustDesk build from GitHub and refuses it unless the SHA-256 matches,
#   4. installs it as a Windows service (skipped when this version or a newer one is already there),
#   5. hands the password to the service, then sets ID server, relay server and key one option at a time
#      (`--option` merges with the service's settings; `--config` would overwrite them with this user's stale copy)
#      and checks them in the service's own config file,
#   6. prints the RustDesk ID, copies it to the clipboard and tests the two server ports.
# Running it again on the same PC is safe: it writes the password and the server settings again.
#
# $key is the server's PUBLIC key; every client needs it, it is not a secret.
# New RustDesk release: change $version and both SHA-256 values (GitHub release API, field "digest"); CI compares them.
# Plain ASCII on purpose: Windows PowerShell 5.1 reads a BOM-less file as ANSI, so messages are Vietnamese without marks.
# Unattended runs (RMM, Intune; already elevated): set $env:RUSTDESK_PASSWORD first and nothing is asked.

function Install-AtcRustDesk {
    $ErrorActionPreference = 'Stop'
    $ProgressPreference = 'SilentlyContinue'
    try {
        $version = '1.5.3'
        $sha256 = @{
            x86_64  = '523ba0efbf62a21739961b62c7daaffb44d3da86139c546b364fd4e1333ed249'
            aarch64 = '4152a661be3ddb0e4d241ba3f3a99051f22ce33d348e7a1ccfaca052c832410e'
        }
        $server = 'rustdesk.atcgroup.cc'
        $key = '1lyTPQkwvv8ZCDe2iHkVn3RMUR5GDqrgQF0irrJt2Uw='
        $minPasswordLength = 8

        # 1. Elevated, 64-bit Windows PowerShell - otherwise run this same function in one and stop here.
        if (-not [Environment]::Is64BitOperatingSystem) {
            throw 'Windows 32-bit: RustDesk khong co ban cho may nay.'
        }
        $isWow64 = -not [Environment]::Is64BitProcess
        $principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
        $isAdmin = $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
        if (-not $isAdmin -or $isWow64) {
            $powershell = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
            if ($isWow64) { $powershell = Join-Path $env:SystemRoot 'Sysnative\WindowsPowerShell\v1.0\powershell.exe' }
            # A temp copy read back through -Command, not -File: an execution policy set by GPO cannot block it.
            $selfCopy = Join-Path ([IO.Path]::GetTempPath()) 'install-atc-rustdesk.ps1'
            Set-Content -LiteralPath $selfCopy -Encoding ASCII -Value "function Install-AtcRustDesk {$(${function:Install-AtcRustDesk})}`r`nInstall-AtcRustDesk"
            $quotedCopy = $selfCopy.Replace("'", "''")
            $launch = "`$f = '$quotedCopy'; `$s = Get-Content -Raw -LiteralPath `$f; Remove-Item -LiteralPath `$f -Force; Invoke-Expression `$s"
            if ($env:RUSTDESK_PASSWORD) {
                # Unattended: nobody can answer a UAC prompt. A 32-bit agent shell gets the 64-bit one, same window.
                if (-not $isAdmin) { throw 'Chay tu dong (RUSTDESK_PASSWORD) can quyen Administrator san.' }
                & $powershell -NoProfile -Command $launch
                return
            }
            Write-Host 'Can quyen Administrator: bam "Yes" o hop thoai Windows, roi lam tiep o cua so moi.' -ForegroundColor Yellow
            Start-Process -FilePath $powershell -Verb RunAs -ArgumentList "-NoProfile -NoExit -Command `"$launch`""
            return
        }

        # Older Windows PowerShell 5.1 offers only TLS 1.0 by default; GitHub needs 1.2.
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

        $arch = 'x86_64'
        $cpu = Get-CimInstance -ClassName Win32_Processor | Select-Object -First 1
        if ($env:PROCESSOR_ARCHITECTURE -eq 'ARM64' -or $env:PROCESSOR_ARCHITEW6432 -eq 'ARM64' -or $cpu.Architecture -eq 12) {
            $arch = 'aarch64'
        }
        $rustdesk = Join-Path $env:ProgramFiles 'RustDesk\rustdesk.exe'
        $uninstallKey = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\RustDesk'
        # The service runs as SYSTEM; RustDesk maps that profile to ServiceProfiles\LocalService (hbb_common config.rs `patch`).
        $serviceConfig = Join-Path $env:SystemRoot 'ServiceProfiles\LocalService\AppData\Roaming\RustDesk\config\RustDesk2.toml'
        $getInstalledVersion = {
            $raw = (Get-ItemProperty -Path $uninstallKey -ErrorAction SilentlyContinue).Version
            $parsed = $null
            if ($raw -and [version]::TryParse(($raw -split '-')[0], [ref]$parsed)) { $parsed }
        }

        # 2. Password first, so everything after it runs without anyone at the keyboard.
        $password = $env:RUSTDESK_PASSWORD
        while (-not $password) {
            $first = Read-Host -Prompt "Dat mat khau co dinh cho may nay (it nhat $minPasswordLength ky tu, khong dau cach)" -AsSecureString
            $second = Read-Host -Prompt 'Go lai mat khau' -AsSecureString
            $typed = (New-Object Net.NetworkCredential('', $first)).Password
            $again = (New-Object Net.NetworkCredential('', $second)).Password
            if ($typed -cne $again) {
                Write-Host 'Hai lan go khong giong nhau - go lai.' -ForegroundColor Yellow
            } elseif ($typed.Length -lt $minPasswordLength) {
                Write-Host "Mat khau phai dai it nhat $minPasswordLength ky tu." -ForegroundColor Yellow
            } elseif ($typed -match '[\s"]') {
                Write-Host 'Mat khau khong duoc co dau cach hay dau ngoac kep.' -ForegroundColor Yellow
            } else {
                $password = $typed
            }
        }

        # 3 + 4. Download, verify, install.
        $installed = & $getInstalledVersion
        if ($installed -and $installed -ge [version]$version -and (Test-Path -LiteralPath $rustdesk)) {
            Write-Host "RustDesk $installed da co san - khong cai lai."
        } else {
            $url = "https://github.com/rustdesk/rustdesk/releases/download/$version/rustdesk-$version-$arch.exe"
            $setup = Join-Path ([IO.Path]::GetTempPath()) "rustdesk-$version-$arch.exe"
            Write-Host "Tai RustDesk $version ($arch) tu GitHub..."
            Invoke-WebRequest -Uri $url -OutFile $setup -UseBasicParsing
            $hash = (Get-FileHash -LiteralPath $setup -Algorithm SHA256).Hash.ToLowerInvariant()
            if ($hash -ne $sha256[$arch]) {
                Remove-Item -LiteralPath $setup -Force
                throw "File tai ve sai SHA-256 ($hash) - khong cai."
            }
            Write-Host 'Dang cai dat (khoang 1 phut)...'
            $installer = Start-Process -FilePath $setup -ArgumentList '--silent-install' -PassThru
            $null = $installer.WaitForExit(180000)
            $deadline = (Get-Date).AddMinutes(2)
            while (-not ((& $getInstalledVersion) -ge [version]$version -and (Test-Path -LiteralPath $rustdesk))) {
                if ((Get-Date) -gt $deadline) { throw 'Cai dat khong xong trong thoi gian cho.' }
                Start-Sleep -Seconds 2
            }
            Remove-Item -LiteralPath $setup -Force -ErrorAction SilentlyContinue
        }

        $service = Get-Service -Name RustDesk -ErrorAction SilentlyContinue
        if (-not $service) {
            & $rustdesk --install-service | Out-Null
            Start-Sleep -Seconds 5
            $service = Get-Service -Name RustDesk
        }
        if ($service.Status -eq 'Stopped') { Start-Service -Name RustDesk }
        try { $service.WaitForStatus('Running', [TimeSpan]::FromSeconds(30)) } catch { Write-Verbose 'RustDesk service still starting' }

        # 5a. Password over IPC. The service acknowledges it, so "Done!" also proves it is listening.
        Write-Host 'Dat mat khau co dinh...'
        $answer = ''
        for ($attempt = 1; $attempt -le 40 -and $answer -notmatch 'Done'; $attempt++) {
            if ($attempt -gt 1) { Start-Sleep -Seconds 3 }
            $answer = (& $rustdesk --password $password | Out-String).Trim()
        }
        $password = $null
        if ($answer -notmatch 'Done') { throw "RustDesk khong nhan mat khau: $answer" }

        # 5b. Server settings. `--option` falls back to this user's own copy when IPC fails, so reading it back proves
        #     nothing; the service's config file does.
        Write-Host "Tro RustDesk ve server $server..."
        $settings = [ordered]@{ 'custom-rendezvous-server' = $server; 'relay-server' = $server; 'key' = $key }
        $applied = $false
        for ($attempt = 1; $attempt -le 10 -and -not $applied; $attempt++) {
            if ($attempt -gt 1) { Start-Sleep -Seconds 3 }
            foreach ($name in $settings.Keys) { & $rustdesk --option $name $settings[$name] | Out-Null }
            Start-Sleep -Seconds 1
            $text = $null
            try { $text = Get-Content -LiteralPath $serviceConfig -Raw } catch { Write-Verbose 'service config not readable' }
            $applied = $true
            foreach ($name in $settings.Keys) {
                if ($null -ne $text) {
                    $pattern = '(?m)^' + [regex]::Escape($name) + '\s*=\s*[\x22\x27]' + [regex]::Escape($settings[$name]) + '[\x22\x27]\s*$'
                    $ok = $text -match $pattern
                } else {
                    $ok = (& $rustdesk --option $name | Out-String).Trim() -eq $settings[$name]
                }
                if (-not $ok) { $applied = $false }
            }
        }
        if (-not $applied) { throw 'Khong ghi duoc cau hinh server vao RustDesk service.' }

        # 6. Result.
        $id = (& $rustdesk --get-id | Out-String).Trim()
        $closed = @()
        foreach ($port in 21116, 21117) {
            $client = New-Object Net.Sockets.TcpClient
            try {
                if (-not ($client.ConnectAsync($server, $port).Wait(5000) -and $client.Connected)) { $closed += $port }
            } catch {
                $closed += $port
            } finally {
                $client.Close()
            }
        }
        Write-Host ''
        Write-Host '==========================================' -ForegroundColor Green
        Write-Host "  RustDesk ID : $id" -ForegroundColor Green
        Write-Host "  Server      : $server" -ForegroundColor Green
        Write-Host '  Mat khau co dinh: da dat' -ForegroundColor Green
        Write-Host '==========================================' -ForegroundColor Green
        try { Set-Clipboard -Value $id; Write-Host 'ID da copy vao clipboard.' } catch { Write-Verbose 'clipboard unavailable' }
        if ($closed.Count) {
            Write-Host ('Canh bao: mang o day chan cong ' + ($closed -join ', ') + " toi $server - RustDesk se khong 'Ready'.") -ForegroundColor Yellow
        } else {
            Write-Host 'Mo RustDesk: goc duoi phai co cham xanh "Ready" / "San sang".'
        }
        Write-Host 'Xong. Co the dong cua so nay.'
    } catch {
        Write-Host ''
        Write-Host ('LOI: ' + $_.Exception.Message) -ForegroundColor Red
        Write-Host 'Chua xong. Chup man hinh nay gui cho admin.' -ForegroundColor Red
    }
}

Install-AtcRustDesk
