# Автонастройка клиента «Летающие Города» под конкретный компьютер.
#
# Скрипт сам смотрит железо и подбирает параметры, поэтому его можно запускать
# на любой машине. Меняет ровно четыре вещи:
#   1. аргументы Java  — сборщик мусора G1 вместо ZGC и объём памяти по ОЗУ;
#   2. options.txt     — ограничение FPS по частоте монитора;
#   3. DistantHorizons — дальность и качество по видеокарте и процессору;
#   4. ничего больше   — шейдеры, дистанция прорисовки и прочее не трогаются,
#                        это личный выбор игрока.
#
# Почему G1, а не ZGC: пресет лаунчера ставит ZGC с флагом -XX:-ZUncommit
# (запрет возвращать память системе) и AlwaysPreTouch. На машине с 4 потоками
# фоновые потоки ZGC отбирают у игры то, чего у неё и так мало, а невозвращаемая
# память доводила систему до предела выделения — на этом падал клиент хоста
# 22 и 24 июля.
#
# Все изменяемые файлы копируются рядом с суффиксом .bak-tune.
# Повторный запуск безопасен.
#
# Параметр -DryRun: только показать, что будет сделано, ничего не менять.

param([switch]$DryRun, [switch]$NoGuard)   # NoGuard — только для проверки скрипта

$ErrorActionPreference = 'Continue'
$HOSTADDR = 'http://192.168.0.234:8181/report'
$log = New-Object System.Text.StringBuilder
function Say([string]$s, [string]$color = 'Gray') {
    Write-Host $s -ForegroundColor $color
    [void]$log.AppendLine($s)
}

Say ''
Say '===  Автонастройка «Летающих Городов»  ===' 'Cyan'
Say ''

# --- не даём испортить настройки: лаунчер переписывает свои файлы при закрытии
$busy = @()
if (Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.ProcessName -match 'prism|pinecone' }) {
    $busy += 'лаунчер'
}
# Игру опознаём по пути инстанса в командной строке. По одному лишь «javaw
# больше 500 МБ» под запрет попадал сервер Minecraft на машине хоста.
$g = Get-CimInstance Win32_Process -Filter "Name='javaw.exe'" -ErrorAction SilentlyContinue |
     Where-Object { $_.CommandLine -like '*\instances\*' }
if ($g) { $busy += 'игра' }
$busy = $busy | Select-Object -Unique
if ($busy -and -not $DryRun -and -not $NoGuard) {
    Say ('СНАЧАЛА ЗАКРОЙ: ' + ($busy -join ' и ') + '.') 'Red'
    Say 'Лаунчер при закрытии перезаписывает свои настройки из памяти,'
    Say 'и правка потеряется. Закрой и запусти этот файл заново.'
    Say ''
    Start-Sleep -Seconds 2
    exit 1
}

# --- железо
$cs   = Get-CimInstance Win32_ComputerSystem
$cpu  = Get-CimInstance Win32_Processor | Select-Object -First 1
$ramGb = [math]::Round($cs.TotalPhysicalMemory / 1GB, 0)
$threads = [int]$cpu.NumberOfLogicalProcessors
$gpus = @(Get-CimInstance Win32_VideoController | Where-Object { $_.Name -notmatch 'Virtual|Parsec|Meta|Basic Display' })
$refresh = ($gpus | Where-Object { $_.CurrentRefreshRate -gt 0 } | Select-Object -First 1).CurrentRefreshRate
if (-not $refresh -or $refresh -lt 30) { $refresh = 60 }
$vramGb = 0
Get-ChildItem 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}' -ErrorAction SilentlyContinue | ForEach-Object {
    $p = Get-ItemProperty $_.PSPath -ErrorAction SilentlyContinue
    if ($p.'HardwareInformation.qwMemorySize') {
        $v = [math]::Round($p.'HardwareInformation.qwMemorySize' / 1GB, 0)
        if ($v -gt $vramGb) { $vramGb = $v }
    }
}

Say ("Железо: {0}, потоков {1}, ОЗУ {2} ГБ, видеопамять {3} ГБ, монитор {4} Гц" -f `
     $cpu.Name.Trim(), $threads, $ramGb, $vramGb, $refresh)

# --- профиль
# Память кучи от ОБЪЁМА ОЗУ, с запасом системе. 8 ГБ кучи на машине с 16 ГБ —
# перебор: клиенту нужна ещё нативная память (Sodium, шейдеры, Distant Horizons),
# и лаунчер справедливо ругается «недостаточно свободной памяти» (поймано у брата
# 25.07.2026: 16 ГБ всего, свободно 3.3 ГБ, куча 8192 -> предупреждение).
if     ($ramGb -ge 24) { $heap = 8192 }
elseif ($ramGb -ge 16) { $heap = 6144 }
elseif ($ramGb -ge 12) { $heap = 5120 }
elseif ($ramGb -ge 8)  { $heap = 4096 }
else                   { $heap = 3072 }

if     ($threads -le 4)  { $dhRadius = 128; $dhQuality = 'LOW';    $dhThreads = 1 }
elseif ($threads -le 8)  { $dhRadius = 192; $dhQuality = 'MEDIUM'; $dhThreads = 2 }
elseif ($threads -le 16) { $dhRadius = 256; $dhQuality = 'MEDIUM'; $dhThreads = 4 }
else                     { $dhRadius = 256; $dhQuality = 'HIGH';   $dhThreads = 6 }
if ($vramGb -gt 0 -and $vramGb -le 6 -and $dhRadius -gt 128) { $dhRadius = 128 }

$jvm = '-XX:+UseG1GC -XX:MaxGCPauseMillis=50 -XX:+ParallelRefProcEnabled -XX:+UseStringDeduplication -XX:+PerfDisableSharedMem'

Say ("Подобрано: память игре {0} МБ, сборщик G1, ограничение FPS {1}, Distant Horizons {2} чанков / {3} / {4} потока(ов)" -f `
     $heap, $refresh, $dhRadius, $dhQuality, $dhThreads)
Say ''

function Backup([string]$p) {
    $b = $p + '.bak-tune'
    if (-not (Test-Path $b)) { Copy-Item $p $b -ErrorAction SilentlyContinue }
}

# Писать ТОЛЬКО так. «Set-Content -Encoding UTF8» в PowerShell 5.1 добавляет BOM,
# а с ним лаунчер не видит секцию [General] в instance.cfg, и Minecraft ломает
# первую строку options.txt.
function Write-NoBom([string]$path, [string[]]$lines) {
    [System.IO.File]::WriteAllLines($path, $lines, (New-Object System.Text.UTF8Encoding $false))
}

function Set-IniKey([string[]]$lines, [string]$key, [string]$value) {
    $done = $false
    $res = @()
    foreach ($l in $lines) {
        if ($l -match ('^' + [regex]::Escape($key) + '=')) {
            if (-not $done) { $res += ($key + '=' + $value); $done = $true }
        } else {
            $res += $l
        }
    }
    if (-not $done) {
        $res2 = @()
        $ins = $false
        foreach ($l in $res) {
            $res2 += $l
            if (-not $ins -and $l -match '^\[General\]') { $res2 += ($key + '=' + $value); $ins = $true }
        }
        if (-not $ins) { $res2 = @($key + '=' + $value) + $res }
        $res = $res2
    }
    return $res
}

# --- ищем сборку
$roots = @((Join-Path $env:APPDATA 'ElyPrismLauncher'), (Join-Path $env:APPDATA 'PrismLauncher'))
$found = 0
foreach ($root in $roots) {
    $instDir = Join-Path $root 'instances'
    if (-not (Test-Path $instDir)) { continue }

    # Готовый набор аргументов лаунчера дописывается ПОСЛЕ наших, поэтому при
    # конфликте побеждает он. Если там выбран ZGC, а мы просим G1, JVM вообще не
    # стартует: «Multiple garbage collectors selected» (поймано у брата
    # 25.07.2026). Отключать надо ДВЕ настройки: UseOptimizedJvmArgs и
    # GarbageCollectorPreset. Допустимые значения последней зашиты в лаунчере:
    # None, G1GC, Shenandoah, ZGC — ставим None, тогда флаги только наши.
    foreach ($gname in @('elyprismlauncher.cfg', 'prismlauncher.cfg')) {
        $g = Join-Path $root $gname
        if (Test-Path $g) {
            $gl = Get-Content $g -Encoding UTF8
            $needs = ($gl | Where-Object { $_ -match '^UseOptimizedJvmArgs=true' -or ($_ -match '^GarbageCollectorPreset=' -and $_ -notmatch '=None$') })
            if ($needs) {
                Say ('  отключаю готовый набор аргументов лаунчера в ' + $gname)
                if (-not $DryRun) {
                    Backup $g
                    $gl = Set-IniKey $gl 'UseOptimizedJvmArgs' 'false'
                    $gl = Set-IniKey $gl 'GarbageCollectorPreset' 'None'
                    Write-NoBom $g $gl
                }
            }
        }
    }

    foreach ($d in Get-ChildItem $instDir -Directory -ErrorAction SilentlyContinue) {
        $mc = Join-Path $d.FullName 'minecraft'
        if (-not (Test-Path (Join-Path $mc 'packwiz-installer-bootstrap.jar'))) { continue }
        $found++
        Say ('--- сборка: ' + $d.Name + ' ---') 'White'

        # 1) аргументы Java и память
        $cfg = Join-Path $d.FullName 'instance.cfg'
        if (Test-Path $cfg) {
            $lines = Get-Content $cfg -Encoding UTF8
            $lines = Set-IniKey $lines 'OverrideJavaArgs' 'true'
            $lines = Set-IniKey $lines 'JvmArgs' $jvm
            $lines = Set-IniKey $lines 'OverrideMemory' 'true'
            $lines = Set-IniKey $lines 'MaxMemAlloc' $heap
            $lines = Set-IniKey $lines 'MinMemAlloc' '1024'
            # набор лаунчера дублируется и в конфиге сборки — глушим и здесь
            $lines = Set-IniKey $lines 'UseOptimizedJvmArgs' 'false'
            $lines = Set-IniKey $lines 'GarbageCollectorPreset' 'None'
            Say ('  память ' + $heap + ' МБ, сборщик мусора G1')
            if (-not $DryRun) { Backup $cfg; Write-NoBom $cfg $lines }
        }

        # 2) ограничение FPS по частоте монитора
        $opt = Join-Path $mc 'options.txt'
        if (Test-Path $opt) {
            $ol = Get-Content $opt -Encoding UTF8
            $cur = ($ol | Where-Object { $_ -match '^maxFps:' }) -replace 'maxFps:', ''
            if ($cur -ne "$refresh") {
                Say ('  ограничение FPS: ' + $cur + ' -> ' + $refresh + ' (по частоте монитора)')
                $ol = $ol | ForEach-Object { if ($_ -match '^maxFps:') { 'maxFps:' + $refresh } else { $_ } }
                if (-not $DryRun) { Backup $opt; Write-NoBom $opt $ol }
            } else {
                Say ('  ограничение FPS уже ' + $refresh)
            }
            $sh = ($ol | Where-Object { $_ -match '^renderDistance:' })
            if ($sh) { Say ('  дистанция прорисовки оставлена как есть (' + $sh + ')') }
        }

        # 3) Distant Horizons
        $dh = Join-Path $mc 'config\DistantHorizons.toml'
        if (Test-Path $dh) {
            $t = [System.IO.File]::ReadAllText($dh)
            $t2 = $t
            $t2 = [regex]::Replace($t2, '(?m)^(\s*lodChunkRenderDistanceRadius\s*=\s*)\d+', ('${1}' + $dhRadius))
            $t2 = [regex]::Replace($t2, '(?m)^(\s*horizontalQuality\s*=\s*)"[A-Z_]+"', ('${1}"' + $dhQuality + '"'))
            $t2 = [regex]::Replace($t2, '(?m)^(\s*verticalQuality\s*=\s*)"[A-Z_]+"', ('${1}"' + $dhQuality + '"'))
            $t2 = [regex]::Replace($t2, '(?m)^(\s*numberOfThreads\s*=\s*)\d+', ('${1}' + $dhThreads))
            $t2 = [regex]::Replace($t2, '(?m)^(\s*threadRunTimeRatio\s*=\s*)"[\d.]+"', '${1}"0.5"')
            Say ('  Distant Horizons: ' + $dhRadius + ' чанков, качество ' + $dhQuality + ', потоков ' + $dhThreads)
            if (-not $DryRun -and $t2 -ne $t) { Backup $dh; [System.IO.File]::WriteAllText($dh, $t2) }
        }

        # 4) предупреждения, которые скрипт чинить не должен
        $iris = Join-Path $mc 'config\iris.properties'
        if ((Test-Path $iris) -and (Get-Content $iris | Where-Object { $_ -match '^enableShaders=true' })) {
            Say '  ВНИМАНИЕ: включены шейдеры. Не трогаю - это твой выбор, но на слабой' 'Yellow'
            Say '  видеокарте они дороже всего остального вместе взятого (выключить: клавиша K).' 'Yellow'
        }
    }
}

if ($found -eq 0) {
    Say 'Сборка «Летающие Города» не найдена.' 'Red'
} else {
    # диск, на котором лежит сборка
    $drive = (Get-Item $roots[0] -ErrorAction SilentlyContinue).PSDrive.Name
    if ($drive) {
        $d = Get-CimInstance Win32_LogicalDisk -Filter ("DeviceID='" + $drive + ":'")
        $free = [math]::Round($d.FreeSpace / 1GB, 1)
        Say ''
        Say ('Свободно на диске ' + $drive + ': ' + $free + ' ГБ')
        if ($free -lt 15) {
            Say 'МАЛО МЕСТА. Игре нужен запас: мир, база дальней прорисовки и логи растут.' 'Red'
            Say 'Ниже 5 ГБ начнутся подвисания и сбои сохранения.' 'Red'
        }
    }
    Say ''
    Say ('Готово' + $(if ($DryRun) { ' (пробный запуск, ничего не изменено)' } else { '. Запускай игру.' })) 'Green'
}

# отчёт хосту, чтобы было видно, что применилось
if (-not $DryRun) {
    try {
        $body = [System.Text.Encoding]::UTF8.GetBytes("=== ОТЧЁТ АВТОНАСТРОЙКИ ===`r`n" + $log.ToString())
        Invoke-RestMethod -Uri $HOSTADDR -Method Post -Body $body -TimeoutSec 20 `
            -Headers @{ 'X-Machine' = ($env:COMPUTERNAME + '-tune') } -ContentType 'text/plain; charset=utf-8' | Out-Null
    } catch { }
}
Start-Sleep -Seconds 3
