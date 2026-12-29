<#
.SYNOPSIS
Creates the five lab accounts that this project needs.

.DESCRIPTION
Creates two emergency accounts with permanent Global Administrator, and three test users with an Entra ID P2 licence.
It looks up only these five usernames. No other account in the tenant is read or changed.
If one of the five already exists, the script asks before it touches that account, and it never resets a password.
It is safe to run again.

Generated passwords go to a file outside the repository, not to the screen.

.EXAMPLE
.\New-LabUsers.ps1 -TenantDomain contoso.onmicrosoft.com -UsageLocation GB -WhatIf
Shows what would happen, without changing anything.
#>
#Requires -Version 5.1
#Requires -Modules Microsoft.Graph.Authentication

[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)]
    [ValidatePattern('^[A-Za-z0-9-]+\.onmicrosoft\.com$')]
    [string] $TenantDomain,

    # two-letter country code, e.g. IN or GB
    [Parameter(Mandatory)]
    [ValidatePattern('^[A-Za-z]{2}$')]
    [string] $UsageLocation,

    [string] $PasswordFile = (Join-Path $HOME 'zt-lab-passwords.csv')
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$globalAdministratorId = '62e90394-69f5-4237-9190-012177145e10' # built-in role template ID
$p2ServicePlanId = 'eec0eb4f-6444-4f95-aba0-50c24d67f998'       # AAD_PREMIUM_P2

$labUsers = @(
    @{ Name = 'breakglass-01'; DisplayName = 'Break Glass 01'; Emergency = $true }
    @{ Name = 'breakglass-02'; DisplayName = 'Break Glass 02'; Emergency = $true }
    @{ Name = 'alex.admin'; DisplayName = 'Alex Admin'; Emergency = $false }
    @{ Name = 'sam.approver'; DisplayName = 'Sam Approver'; Emergency = $false }
    @{ Name = 'pat.pilot'; DisplayName = 'Pat Pilot'; Emergency = $false }
)

function Invoke-Graph {
    param([string] $Method = 'GET', [string] $Path, [hashtable] $Body, [int] $Attempts = 1)

    $request = @{ Method = $Method; Uri = "https://graph.microsoft.com/v1.0$Path"; OutputType = 'PSObject' }
    if ($Body) {
        $request.Body = ConvertTo-Json $Body -Depth 5
        $request.ContentType = 'application/json'
    }

    for ($attempt = 1; ; $attempt++) {
        try { return Invoke-MgGraphRequest @request }
        catch {
            if ($attempt -ge $Attempts) { throw }
            # new users take a few seconds to replicate
            Start-Sleep -Seconds 5
        }
    }
}

function New-RandomPassword {
    $alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789!#%*+-_?'
    $limit = 256 - (256 % $alphabet.Length) # avoid modulo bias
    $generator = [System.Security.Cryptography.RandomNumberGenerator]::Create()
    $byte = New-Object byte[] 1
    try {
        do {
            $password = ''
            while ($password.Length -lt 24) {
                $generator.GetBytes($byte)
                if ($byte[0] -lt $limit) { $password += $alphabet[$byte[0] % $alphabet.Length] }
            }
        } until ($password -cmatch '[A-Z]' -and $password -cmatch '[a-z]' -and $password -match '\d' -and $password -match '[^A-Za-z0-9]')
    }
    finally { $generator.Dispose() }
    $password
}

function Assert-OutsideRepository([string] $Path) {
    $folder = Split-Path -Parent $Path
    while ($folder) {
        if (Test-Path (Join-Path $folder '.git')) { throw "The password file must not be inside a Git repository: $Path" }
        $folder = Split-Path -Parent $folder
    }
}

function Get-P2Licence {
    $licences = @((Invoke-Graph -Path '/subscribedSkus').value | Where-Object {
            $_.capabilityStatus -eq 'Enabled' -and $_.servicePlans.servicePlanId -contains $p2ServicePlanId
        })
    # standalone P2 before bundles like E5
    $licences | Sort-Object { $_.skuPartNumber -ne 'AAD_PREMIUM_P2' } |
        Where-Object { $_.prepaidUnits.enabled -gt $_.consumedUnits } | Select-Object -First 1
}

$PasswordFile = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($PasswordFile)
Assert-OutsideRepository $PasswordFile
$UsageLocation = $UsageLocation.ToUpperInvariant()

Connect-MgGraph -TenantId $TenantDomain -NoWelcome -ContextScope Process -Scopes @(
    'User.ReadWrite.All', 'LicenseAssignment.Read.All', 'RoleManagement.ReadWrite.Directory'
)

# 5.1 needs NoTypeInformation, 7 warns about it
$csvOptions = if ($PSVersionTable.PSVersion.Major -lt 6) { @{ NoTypeInformation = $true } } else { @{} }

$results = foreach ($labUser in $labUsers) {
    $upn = "$($labUser.Name)@$TenantDomain"
    $result = [pscustomobject]@{ User = $labUser.Name; Account = ''; Access = '' }
    $result # output now so skipped users still show in the table

    $filter = [uri]::EscapeDataString("userPrincipalName eq '$upn'")
    $user = (Invoke-Graph -Path "/users?`$filter=$filter&`$select=id,displayName,usageLocation,createdDateTime").value |
        Select-Object -First 1

    if ($user) {
        $result.Account = 'Already existed'
        $question = "$($labUser.Name) already exists as '$($user.displayName)', created $($user.createdDateTime). Is it your lab account? (y/N)"
        if (-not $WhatIfPreference -and (Read-Host $question) -ne 'y') {
            $result.Access = 'Skipped, not changed'
            continue
        }
        if (-not $user.usageLocation -and $PSCmdlet.ShouldProcess($upn, "Set usage location to $UsageLocation")) {
            Invoke-Graph -Method PATCH -Path "/users/$($user.id)" -Body @{ usageLocation = $UsageLocation } | Out-Null
        }
    }
    elseif ($PSCmdlet.ShouldProcess($upn, 'Create user')) {
        $password = New-RandomPassword
        # write the password before creating the account
        [pscustomobject]@{ UserPrincipalName = $upn; Password = $password } |
            Export-Csv -Path $PasswordFile -Append -Encoding UTF8 @csvOptions

        $body = @{
            accountEnabled    = $true
            displayName       = $labUser.DisplayName
            mailNickname      = $labUser.Name
            userPrincipalName = $upn
            usageLocation     = $UsageLocation
            passwordProfile   = @{ password = $password; forceChangePasswordNextSignIn = $false }
        }
        if ($labUser.Emergency) { $body.passwordPolicies = 'DisablePasswordExpiration' }
        $user = Invoke-Graph -Method POST -Path '/users' -Body $body
        $result.Account = 'Created'
    }
    else {
        $result.Account = 'Would be created'
    }

    $userId = if ($user) { $user.id } else { $null }

    if ($labUser.Emergency) {
        $assigned = $false
        if ($userId) {
            $filter = [uri]::EscapeDataString("principalId eq '$userId' and roleDefinitionId eq '$globalAdministratorId' and directoryScopeId eq '/'")
            $assigned = @((Invoke-Graph -Path "/roleManagement/directory/roleAssignments?`$filter=$filter").value).Count -gt 0
        }
        if ($assigned) { $result.Access = 'Global Administrator' }
        elseif ($PSCmdlet.ShouldProcess($upn, 'Assign Global Administrator permanently')) {
            Invoke-Graph -Method POST -Path '/roleManagement/directory/roleAssignments' -Attempts 6 -Body @{
                principalId = $userId; roleDefinitionId = $globalAdministratorId; directoryScopeId = '/'
            } | Out-Null
            $result.Access = 'Global Administrator'
        }
        continue
    }

    $licensed = $false
    if ($userId) {
        $details = @((Invoke-Graph -Path "/users/$userId/licenseDetails" -Attempts 6).value)
        $licensed = @($details | Where-Object { $_.servicePlans.servicePlanId -contains $p2ServicePlanId }).Count -gt 0
    }
    if ($licensed) { $result.Access = 'P2 licence' }
    else {
        $licence = Get-P2Licence
        if (-not $licence) {
            $result.Access = 'NO FREE P2 LICENCE'
        }
        elseif ($PSCmdlet.ShouldProcess($upn, "Assign licence $($licence.skuPartNumber)")) {
            Invoke-Graph -Method POST -Path "/users/$userId/assignLicense" -Attempts 6 -Body @{
                addLicenses = @(@{ skuId = $licence.skuId }); removeLicenses = @()
            } | Out-Null
            $result.Access = 'P2 licence'
        }
    }
}

$results | Format-Table -AutoSize | Out-Host

if (Test-Path $PasswordFile) {
    Write-Warning "Passwords are in $PasswordFile. Move them to a password manager, then delete the file."
}
