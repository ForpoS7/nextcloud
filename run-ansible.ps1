param(
    [string]$PrivateKeyPath = "$env:USERPROFILE/.ssh/id_ed25519"
)

$ErrorActionPreference = 'Stop'
foreach ($name in @('NEXTCLOUD_DB_PASSWORD', 'NEXTCLOUD_ADMIN_PASSWORD')) {
    if (-not [Environment]::GetEnvironmentVariable($name, 'Process')) {
        throw "Set $name before starting the playbook."
    }
}

$publicIp = (terraform "-chdir=$PSScriptRoot" output -raw vm_public_ip)
if ($LASTEXITCODE -ne 0 -or -not $publicIp) {
    throw 'Apply Terraform before launching Ansible.'
}

$ipAddress = $null
if (-not [System.Net.IPAddress]::TryParse($publicIp, [ref]$ipAddress) -or
    $ipAddress.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
    throw 'Terraform did not return a valid IPv4 address.'
}

$ansibleDir = Join-Path $PSScriptRoot 'ansible'
$inventoryPath = Join-Path $ansibleDir 'inventory.ini'
@(
    '[nextcloud]'
    "nextcloud ansible_host=$publicIp ansible_user=ubuntu ansible_python_interpreter=/usr/bin/python3"
) | Set-Content -LiteralPath $inventoryPath -Encoding ascii

$resolvedKey = (Resolve-Path -LiteralPath $PrivateKeyPath).Path
$wslKey = (wsl -d Ubuntu --exec wslpath -a $resolvedKey).Trim()
if ($LASTEXITCODE -ne 0 -or -not $wslKey) {
    throw 'Could not resolve SSH key in WSL.'
}
$wslAnsibleDir = (wsl -d Ubuntu --exec wslpath -a $ansibleDir).Trim()
if ($LASTEXITCODE -ne 0 -or -not $wslAnsibleDir) {
    throw 'Could not resolve Ansible directory in WSL.'
}

$originalWslEnv = $env:WSLENV
try {
    $forwarded = @($originalWslEnv -split ':' | Where-Object {
        $_ -and ($_ -split '/')[0] -notin @('NEXTCLOUD_DB_PASSWORD', 'NEXTCLOUD_ADMIN_PASSWORD')
    })
    $env:WSLENV = ($forwarded + 'NEXTCLOUD_DB_PASSWORD' + 'NEXTCLOUD_ADMIN_PASSWORD') -join ':'
    wsl -d Ubuntu --cd $wslAnsibleDir --exec bash ./run.sh $wslKey
    $ansibleExit = $LASTEXITCODE
} finally {
    $env:WSLENV = $originalWslEnv
}
exit $ansibleExit
