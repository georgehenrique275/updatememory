#Requires -RunAsAdministrator   # Recomendado para leitura correta do SMBIOS

Write-Host "=== Relatório de Memória (Corrigido e Confiável) ===`n" -ForegroundColor Cyan

# ---------- 1. Informações do array ----------
$memArray   = Get-CimInstance Win32_PhysicalMemoryArray | Select-Object -First 1
$memModules = Get-CimInstance Win32_PhysicalMemory

$totalSlots = $memArray.MemoryDevices

# ---------- 2. Capacidade máxima (SMBIOS → fallback WMI → estimativa) ----------
$maxCapacityGB = $null

try {
    $smbios = Get-CimInstance -Namespace "root\wmi" -ClassName "MSSMBios_RawSMBiosTables" -ErrorAction Stop
    $data   = $smbios.SMBiosData

    # Tipo 17 = Physical Memory Array (System Memory)
    $type17Offset = [BitConverter]::ToUInt16($data, 4) * 256 + [BitConverter]::ToUInt16($data, 2)
    if ($type17Offset -lt $data.Length - 12) {
        $maxCapRaw = [BitConverter]::ToUInt64($data, $type17Offset + 12)   # Extended Max Capacity (bytes)
        if ($maxCapRaw -gt 0 -and $maxCapRaw -ne [UInt64]::MaxValue) {
            $maxCapacityGB = [math]::Round($maxCapRaw / 1GB, 2)
        }
    }
}
catch { }

# Fallback WMI (só se > 16 GB)
if (-not $maxCapacityGB -or $maxCapacityGB -lt 16) {
    $wmiKB = $memArray.MaxCapacity
    if ($wmiKB -gt 16MB) {
        $maxCapacityGB = [math]::Round($wmiKB / 1MB, 2)
    }
    else {
        # Estimativa conservadora: 32 GB por slot (DDR4/DDR5)
        $maxCapacityGB = $totalSlots * 32
        Write-Host "Aviso: MaxCapacity WMI inválido ($($wmiKB/1MB) MB). Estimativa: $totalSlots slots × 32 GB = $maxCapacityGB GB" -ForegroundColor Yellow
    }
}

Write-Host "Slots de memória: $totalSlots"
Write-Host "Capacidade máxima suportada: $maxCapacityGB GB`n"

# ---------- 3. Módulos instalados ----------
Write-Host "--- Módulos instalados ---" -ForegroundColor Green
$slotIndex = 1
$totalInstalledGB = 0

foreach ($module in $memModules) {
    $capacityGB = [math]::Round($module.Capacity / 1GB, 2)
    $totalInstalledGB += $capacityGB

    $speed       = if ($module.Speed)       { "$($module.Speed) MHz" } else { "Desconhecida" }
    $manufacturer= if ($module.Manufacturer){ $module.Manufacturer.Trim() } else { "Desconhecido" }
    $partNumber  = if ($module.PartNumber)  { $module.PartNumber.Trim() }   else { "Desconhecido" }

    Write-Host ("Slot {0}: {1} GB | {2} | {3} ({4})" -f $slotIndex, $capacityGB, $speed, $manufacturer, $partNumber)
    $slotIndex++
}

# ---------- 4. Slots vazios (CORRIGIDO) ----------
$usedSlots = $memModules.Count
if ($usedSlots -lt $totalSlots) {
    Write-Host "`n--- Slots vazios ---" -ForegroundColor Yellow
    for ($i = $usedSlots + 1; $i -le $totalSlots; $i++) {
        # Opção 1: delimitador ${}
        Write-Host "Slot ${i}: [VAZIO]"

        # Opção 2: -f (mais legível)
        # Write-Host ("Slot {0}: [VAZIO]" -f $i)

        # Opção 3: aspas simples
        # Write-Host 'Slot '$i': [VAZIO]'
    }
}

# ---------- 5. Resumo ----------
Write-Host "`n=== Resumo ===" -ForegroundColor Cyan
Write-Host "Memória instalada: $totalInstalledGB GB em $usedSlots/$totalSlots slots"
Write-Host "Espaço disponível: $($maxCapacityGB - $totalInstalledGB) GB (aprox.)"
Write-Host "Capacidade máxima: $maxCapacityGB GB"