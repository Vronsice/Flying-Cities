# Сбор характеристик компьютера для настройки клиента «Летающие Города».
#
# Собирает не только железо, но и то, что реально решает в модсборке:
# одно- или двухканальную память, настоящий объём видеопамяти (WMI врёт выше
# 4 ГБ), тип диска под сборкой (Distant Horizons держит на нём базу),
# ограничения ноутбука по питанию, выбор дискретной видеокарты для javaw
# и текущие игровые настройки.
#
# Отчёт кладётся на рабочий стол И отправляется на ноутбук хоста, чтобы
# ничего не пересылать руками.

$ErrorActionPreference = 'Continue'
$HOSTADDR = 'http://192.168.0.234:8181/report'
$out = New-Object System.Text.StringBuilder

function Add-Line([string]$s) { [void]$out.AppendLine($s) }
function Add-Head([string]$s) { Add-Line ''; Add-Line ('=== ' + $s + ' ===') }
function Try-Get([scriptblock]$b, [string]$what) {
    try { & $b } catch { Add-Line ("   не удалось получить ${what}: " + $_.Exception.Message) }
}

Write-Host 'Собираю характеристики, это займёт полминуты...' -ForegroundColor Cyan

Add-Line ('Отчёт о компьютере: ' + $env:COMPUTERNAME + ' / пользователь ' + $env:USERNAME)
Add-Line ('Снят: ' + (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'))

Add-Head 'Система'
Try-Get {
    $os = Get-CimInstance Win32_OperatingSystem
    $cs = Get-CimInstance Win32_ComputerSystem
    Add-Line ('   ОС: ' + $os.Caption + ' (сборка ' + $os.BuildNumber + ', ' + $os.OSArchitecture + ')')
    Add-Line ('   Установлена: ' + $os.InstallDate)
    Add-Line ('   Работает без перезагрузки: ' + [math]::Round(((Get-Date) - $os.LastBootUpTime).TotalHours, 1) + ' ч')
    Add-Line ('   Компьютер: ' + $cs.Manufacturer + ' ' + $cs.Model)
    $chassis = (Get-CimInstance Win32_SystemEnclosure).ChassisTypes -join ','
    $laptop = @(8, 9, 10, 14, 30, 31, 32) -contains ([int](($chassis -split ',')[0]))
    Add-Line ('   Тип корпуса: ' + $chassis + $(if ($laptop) { '  (НОУТБУК)' } else { '  (настольный)' }))
} 'систему'

Add-Head 'Процессор'
Try-Get {
    foreach ($c in Get-CimInstance Win32_Processor) {
        Add-Line ('   ' + $c.Name.Trim())
        Add-Line ('   ядер: ' + $c.NumberOfCores + ', потоков: ' + $c.NumberOfLogicalProcessors +
                  ', максимальная частота: ' + $c.MaxClockSpeed + ' МГц, сейчас: ' + $c.CurrentClockSpeed + ' МГц')
        Add-Line ('   кэш L2: ' + [math]::Round($c.L2CacheSize / 1024, 1) + ' МБ, L3: ' + [math]::Round($c.L3CacheSize / 1024, 1) + ' МБ')
    }
} 'процессор'

Add-Head 'Оперативная память'
Try-Get {
    $cs = Get-CimInstance Win32_ComputerSystem
    Add-Line ('   всего: ' + [math]::Round($cs.TotalPhysicalMemory / 1GB, 1) + ' ГБ')
    $mods = Get-CimInstance Win32_PhysicalMemory
    Add-Line ('   планок: ' + $mods.Count)
    foreach ($m in $mods) {
        Add-Line ('     слот ' + $m.DeviceLocator + ' (' + $m.BankLabel + '): ' +
                  [math]::Round($m.Capacity / 1GB, 0) + ' ГБ, ' + $m.Speed + ' МГц, ' +
                  $m.Manufacturer + ' ' + $m.PartNumber)
    }
    $banks = ($mods | Select-Object -ExpandProperty BankLabel -Unique).Count
    Add-Line ('   РЕЖИМ: ' + $(if ($mods.Count -ge 2) { 'скорее всего двухканальный (планок ' + $mods.Count + ')' } else { 'ОДНОКАНАЛЬНЫЙ — это минус 20-30% FPS, стоит добавить вторую планку' }))
    $os = Get-CimInstance Win32_OperatingSystem
    Add-Line ('   свободно сейчас: ' + [math]::Round($os.FreePhysicalMemory / 1MB, 1) + ' ГБ')
    Add-Line ('   предел выделения (ОЗУ+подкачка): ' + [math]::Round($os.TotalVirtualMemorySize / 1MB, 1) + ' ГБ, свободно ' + [math]::Round($os.FreeVirtualMemory / 1MB, 1) + ' ГБ')
    $auto = (Get-CimInstance Win32_ComputerSystem).AutomaticManagedPagefile
    Add-Line ('   файл подкачки управляется системой: ' + $auto)
    Get-CimInstance Win32_PageFileUsage -ErrorAction SilentlyContinue | ForEach-Object {
        Add-Line ('     ' + $_.Name + ': размер ' + $_.AllocatedBaseSize + ' МБ, пик использования ' + $_.PeakUsage + ' МБ')
    }
} 'память'

Add-Head 'Видеокарта'
Try-Get {
    foreach ($g in Get-CimInstance Win32_VideoController) {
        Add-Line ('   ' + $g.Name)
        Add-Line ('     драйвер: ' + $g.DriverVersion + ' от ' + $(if ($g.DriverDate) { (Get-Date $g.DriverDate -Format 'yyyy-MM-dd') } else { '?' }))
        Add-Line ('     режим экрана: ' + $g.CurrentHorizontalResolution + 'x' + $g.CurrentVerticalResolution +
                  ' @ ' + $g.CurrentRefreshRate + ' Гц')
    }
    # Настоящий объём видеопамяти: WMI обрезает на 4 ГБ, берём из реестра
    $key = 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}'
    Get-ChildItem $key -ErrorAction SilentlyContinue | ForEach-Object {
        $p = Get-ItemProperty $_.PSPath -ErrorAction SilentlyContinue
        if ($p.'HardwareInformation.qwMemorySize') {
            Add-Line ('   видеопамять (из реестра): ' + [math]::Round($p.'HardwareInformation.qwMemorySize' / 1GB, 1) + ' ГБ  [' + $p.DriverDesc + ']')
        }
    }
    # Аппаратное планирование GPU — влияет на плавность
    $hags = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers' -Name HwSchMode -ErrorAction SilentlyContinue).HwSchMode
    Add-Line ('   аппаратное планирование GPU (HwSchMode): ' + $(switch ($hags) { 2 { 'включено' } 1 { 'выключено' } default { 'не задано' } }))
    # Какую видеокарту Windows назначила javaw (критично для ноутбуков)
    Add-Line '   предпочтение GPU для javaw (Windows):'
    $pref = Get-ItemProperty 'HKCU:\SOFTWARE\Microsoft\DirectX\UserGpuPreferences' -ErrorAction SilentlyContinue
    $hits = @()
    if ($pref) {
        $hits = @($pref.PSObject.Properties | Where-Object { $_.Name -match 'javaw|java\.exe' })
    }
    if ($hits.Count -gt 0) {
        foreach ($h in $hits) { Add-Line ('     ' + $h.Name + ' -> ' + $h.Value) }
    } else {
        Add-Line '     не задано (Windows выбирает сам)'
    }
} 'видеокарту'

Add-Head 'Мониторы'
Try-Get {
    $any = $false
    Get-CimInstance -Namespace root\wmi WmiMonitorBasicDisplayParams -ErrorAction SilentlyContinue | ForEach-Object {
        $any = $true
        $d = [math]::Sqrt([math]::Pow($_.MaxHorizontalImageSize, 2) + [math]::Pow($_.MaxVerticalImageSize, 2)) / 2.54
        Add-Line ('   экран примерно ' + [math]::Round($d, 1) + '"')
    }
    if (-not $any) { Add-Line '   данных нет; разрешение и частота указаны выше, в разделе про видеокарту' }
} 'мониторы'

Add-Head 'Диски'
Try-Get {
    Get-PhysicalDisk -ErrorAction SilentlyContinue | ForEach-Object {
        Add-Line ('   ' + $_.FriendlyName + ': ' + [math]::Round($_.Size / 1GB, 0) + ' ГБ, тип ' + $_.MediaType + ', подключение ' + $_.BusType)
    }
    Get-CimInstance Win32_LogicalDisk -Filter 'DriveType=3' | ForEach-Object {
        Add-Line ('   диск ' + $_.DeviceID + ' свободно ' + [math]::Round($_.FreeSpace / 1GB, 1) + ' из ' + [math]::Round($_.Size / 1GB, 1) + ' ГБ')
    }
} 'диски'

Add-Head 'Что занимает системный диск'
Try-Get {
    $sys = $env:SystemDrive          # обычно C:
    Add-Line ('   разбор диска ' + $sys + ' — что можно освободить без удаления своих файлов')

    # Гибернация: сам файл прочитать нельзя (нет доступа даже с -Force),
    # поэтому смотрим реестр и считаем ожидаемый размер от объёма ОЗУ.
    $hib = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Power' -ErrorAction SilentlyContinue).HibernateEnabled
    if ($hib -eq 1) {
        $pct = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Power' -ErrorAction SilentlyContinue).HiberFileSizePercent
        if (-not $pct) { $pct = 40 }
        $gb = [math]::Round(((Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory / 1GB) * $pct / 100, 1)
        Add-Line ('     hiberfil.sys    ~' + $gb + ' ГБ  <- гибернация ВКЛЮЧЕНА; на стационарном ПК')
        Add-Line ('                            обычно не нужна, освобождается командой powercfg /h off')
    } else {
        Add-Line '     гибернация выключена (hiberfil.sys места не занимает)'
    }

    # системные файлы, которые часто съедают десятки гигабайт
    foreach ($f in @('hiberfil.sys', 'pagefile.sys', 'swapfile.sys')) {
        $p = Join-Path ($sys + '\') $f
        $i = Get-Item $p -Force -ErrorAction SilentlyContinue
        if ($i) {
            $note = switch ($f) {
                'hiberfil.sys' { '  <- файл гибернации, на стационарном ПК обычно не нужен (powercfg /h off)' }
                'pagefile.sys' { '  <- файл подкачки, можно перенести на другой диск' }
                default { '' }
            }
            Add-Line ('     ' + $f.PadRight(16) + [math]::Round($i.Length / 1GB, 1) + ' ГБ' + $note)
        }
    }

    # крупные папки: считаем только по списку кандидатов, полный обход диска долгий
    $cands = @()
    foreach ($base in @("$sys\Users\$env:USERNAME", "$sys\Program Files", "$sys\Program Files (x86)",
                        "$sys\ProgramData", "$sys\Games", "$sys\Windows.old")) {
        if (Test-Path $base) {
            if ($base -like '*Windows.old') {
                $cands += Get-Item $base
            } else {
                $cands += Get-ChildItem $base -Directory -Force -ErrorAction SilentlyContinue
            }
        }
    }
    $cands += Get-Item "$sys\Windows\SoftwareDistribution\Download" -ErrorAction SilentlyContinue
    $sizes = @()
    foreach ($c in $cands) {
        $s = (Get-ChildItem $c.FullName -Recurse -File -Force -ErrorAction SilentlyContinue |
              Measure-Object Length -Sum).Sum
        if ($s -gt 1GB) { $sizes += [PSCustomObject]@{ Путь = $c.FullName; ГБ = [math]::Round($s / 1GB, 1) } }
    }
    Add-Line '   папки крупнее 1 ГБ:'
    foreach ($r in ($sizes | Sort-Object ГБ -Descending | Select-Object -First 18)) {
        Add-Line ('     ' + $r.ГБ.ToString().PadLeft(6) + ' ГБ  ' + $r.Путь)
    }
} 'разбор диска'

Add-Head 'Питание (важно для ноутбука)'
Try-Get {
    $b = Get-CimInstance Win32_Battery -ErrorAction SilentlyContinue
    if ($b) {
        Add-Line ('   батарея есть, заряд ' + $b.EstimatedChargeRemaining + '%, состояние ' + $b.BatteryStatus + ' (2 = питание от сети)')
    } else {
        Add-Line '   батареи нет (настольный компьютер)'
    }
    $scheme = (powercfg /getactivescheme) -join ' '
    Add-Line ('   схема электропитания: ' + $scheme.Trim())
} 'питание'

Add-Head 'Java и лаунчер'
Try-Get {
    $inst = Join-Path $env:APPDATA 'ElyPrismLauncher\instances'
    if (-not (Test-Path "$inst\*")) { $inst = Join-Path $env:APPDATA 'PrismLauncher\instances' }
    Add-Line ('   папка сборок: ' + $inst)
    $g = Join-Path (Split-Path $inst -Parent) 'elyprismlauncher.cfg'
    if (-not (Test-Path $g)) { $g = Join-Path (Split-Path $inst -Parent) 'prismlauncher.cfg' }
    if (Test-Path $g) {
        Get-Content $g | Select-String 'MemAlloc|JvmArgs|GarbageCollectorPreset|UseOptimizedJvmArgs|JavaPath' | ForEach-Object { Add-Line ('   [глобально] ' + $_.Line) }
    }
    Get-ChildItem $inst -Directory -ErrorAction SilentlyContinue | ForEach-Object {
        $mc = Join-Path $_.FullName 'minecraft'
        if (Test-Path (Join-Path $mc 'packwiz-installer-bootstrap.jar')) {
            Add-Line ('   --- сборка: ' + $_.Name + ' ---')
            Add-Line ('   путь: ' + $mc)
            $cfg = Join-Path $_.FullName 'instance.cfg'
            if (Test-Path $cfg) {
                Get-Content $cfg | Select-String 'MemAlloc|JvmArgs|OverrideJavaArgs|JavaVersion|JavaPath|PreLaunchCommand' | ForEach-Object { Add-Line ('     ' + $_.Line) }
            }
            $n = (Get-ChildItem (Join-Path $mc 'mods') -Filter *.jar -ErrorAction SilentlyContinue).Count
            Add-Line ('     модов: ' + $n)
            $opt = Join-Path $mc 'options.txt'
            if (Test-Path $opt) {
                Add-Line '     настройки графики (options.txt):'
                Get-Content $opt | Select-String '^renderDistance|^simulationDistance|^graphicsMode|^maxFps|^enableVsync|^ao:|^biomeBlendRadius|^entityShadows|^particles|^cloudStatus|^gamma|^guiScale|^resourcePacks' | ForEach-Object { Add-Line ('       ' + $_.Line) }
            }
            $iris = Join-Path $mc 'config\iris.properties'
            if (Test-Path $iris) {
                Get-Content $iris | Select-String 'shaderPack|enableShaders' | ForEach-Object { Add-Line ('       [шейдеры] ' + $_.Line) }
            }
            $dh = Join-Path $mc 'config\DistantHorizons.toml'
            if (Test-Path $dh) {
                Add-Line '     Distant Horizons:'
                Get-Content $dh | Select-String 'lodChunkRenderDistanceRadius|numberOfThreads|threadRunTimeRatio|drawResolution|verticalQuality|horizontalQuality|enableDistantGeneration' | ForEach-Object { Add-Line ('       ' + $_.Line.Trim()) }
            }
            # свежие ошибки нехватки памяти в логах
            $logs = Join-Path $mc 'logs'
            if (Test-Path $logs) {
                $oom = (Select-String -Path (Join-Path $logs '*.log') -Pattern 'OutOfMemoryError' -ErrorAction SilentlyContinue).Count
                Add-Line ('     ошибок нехватки памяти в свежих логах: ' + $oom)
                # САМОЕ ВАЖНОЕ для ноутбука: на какой видеокарте игра реально
                # рендерила. На гибридной графике Windows часто отдаёт javaw
                # встроенному видеоядру, и это втрое роняет FPS.
                $last = Get-ChildItem $logs -Filter '*.log' -ErrorAction SilentlyContinue |
                        Sort-Object LastWriteTime -Descending | Select-Object -First 1
                if ($last) {
                    Add-Line ('     последний запуск игры: ' + $last.LastWriteTime)
                    $gl = Select-String -Path $last.FullName -ErrorAction SilentlyContinue `
                          -Pattern 'Backend API|OpenGL Version|GL_RENDERER|Graphics card|Device:|Loaded \d+ mods|Vendor:' |
                          Select-Object -First 8
                    foreach ($g in $gl) { Add-Line ('       ' + ($g.Line -replace '^\[[^\]]+\]\s*', '').Trim()) }
                    $ft = Select-String -Path $last.FullName -Pattern 'Reducing render distance|out of memory|GLFW error' -ErrorAction SilentlyContinue | Select-Object -First 3
                    foreach ($f in $ft) { Add-Line ('       ! ' + ($f.Line -replace '^\[[^\]]+\]\s*', '').Trim()) }
                }
            }
        }
    }
} 'Java и лаунчер'

Add-Head 'Что ещё занимает память прямо сейчас'
Try-Get {
    Get-Process | Sort-Object WorkingSet64 -Descending | Select-Object -First 10 | ForEach-Object {
        Add-Line ('   ' + $_.ProcessName.PadRight(24) + [math]::Round($_.WorkingSet64 / 1GB, 2) + ' ГБ')
    }
} 'процессы'

# --- сохранить и отправить ---
$text = $out.ToString()
$desk = [Environment]::GetFolderPath('Desktop')
$file = Join-Path $desk ('ПК-' + $env:COMPUTERNAME + '.txt')
[System.IO.File]::WriteAllText($file, $text, (New-Object System.Text.UTF8Encoding $true))
Write-Host ''
Write-Host ('Отчёт сохранён: ' + $file) -ForegroundColor Green

try {
    $bytes = [System.Text.Encoding]::UTF8.GetBytes($text)
    Invoke-RestMethod -Uri $HOSTADDR -Method Post -Body $bytes -TimeoutSec 30 `
        -Headers @{ 'X-Machine' = $env:COMPUTERNAME } -ContentType 'text/plain; charset=utf-8' | Out-Null
    Write-Host 'Отчёт отправлен на ноутбук хоста. Пересылать ничего не нужно.' -ForegroundColor Green
} catch {
    Write-Host 'Отправить не удалось - ноутбук хоста недоступен.' -ForegroundColor Yellow
    Write-Host ('Причина: ' + $_.Exception.Message) -ForegroundColor DarkYellow
    Write-Host 'Тогда просто пришли файл с рабочего стола.' -ForegroundColor Yellow
}
Write-Host ''
Write-Host 'Готово. Можно закрывать окно.'
Start-Sleep -Seconds 3
