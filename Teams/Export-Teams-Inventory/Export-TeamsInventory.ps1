#Requires -Version 5.1
#Requires -Modules MicrosoftTeams, Microsoft.Online.SharePoint.PowerShell
<#
.SYNOPSIS
Export All Teams and Workspace Privacy to CSV.
.DESCRIPTION
Connects interactively to Teams and SharePoint Online, retrieves Teams without
membership, visibility or archive filters, and matches main SharePoint sites
by Microsoft 365 group ID. Exports DisplayName, GUID, SharePointSiteUrl and
PrivacyStatus. This script reads tenant settings; it does not change them.

Use administrative accounts in the SAME TENANT for both services. For a
Multi-Geo tenant, supply every relevant SharePoint geo admin centre URL.
Unresolved or ambiguous site URLs are left blank with warnings; Teams are
never dropped because their site URL could not be resolved.
.PARAMETER SharePointAdminUrl
Optional SharePoint admin centre URL(s). If omitted, prompts for one URL.
For Multi-Geo, supply all relevant geo admin centre URLs as an array.
.PARAMETER CsvPath
Output CSV file. Defaults to a timestamped file in output/ beneath the current
working directory. Missing parent directories are created. Existing files
are never overwritten; specify a different path to create another report.
.EXAMPLE
.\Export-TeamsInventory.ps1
.EXAMPLE
.\Export-TeamsInventory.ps1 -CsvPath .\output\Teams-Inventory.csv
.EXAMPLE
.\Export-TeamsInventory.ps1 -SharePointAdminUrl (Read-Host 'SharePoint admin URL')
.NOTES
Install prerequisites once:
Install-Module MicrosoftTeams -Scope CurrentUser
Install-Module Microsoft.Online.SharePoint.PowerShell -Scope CurrentUser

Use a Teams Administrator account for tenant-wide Teams discovery and a
SharePoint Administrator account with access required to enumerate sites.
Connections are left available after the script finishes; SPO remains
connected to the last queried geo. Account permissions determine coverage.
Deleted Teams and sites in the SharePoint recycle bin are not inventoried.
Private/shared channel sites are not exported as the main Team site.
Reports contain tenant information. Keep them out of public repositories.

https://learn.microsoft.com/powershell/module/microsoftteams/get-team
https://learn.microsoft.com/powershell/module/microsoft.online.sharepoint.powershell/get-sposite
#>
[CmdletBinding()]
param (
    [ValidateNotNullOrEmpty()]
    [string[]]$SharePointAdminUrl,

    [ValidateNotNullOrEmpty()]
    [string]$CsvPath = (Join-Path -Path (Get-Location).Path -ChildPath (
        'output/Teams-Inventory-{0}.csv' -f (Get-Date -Format 'yyyyMMdd-HHmmss-fff')
    ))
)

Set-StrictMode -Version Latest

# Validate local settings before asking the user to authenticate.
$outputPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($CsvPath)
if (Test-Path -LiteralPath $outputPath) {
    throw "Output already exists: $outputPath. Supply a new -CsvPath."
}

if (-not $SharePointAdminUrl) {
    $SharePointAdminUrl = @(Read-Host 'Enter your SharePoint admin centre URL')
}
$adminUrls = @($SharePointAdminUrl | ForEach-Object { $_.Trim().TrimEnd('/') } |
    Select-Object -Unique)

foreach ($adminUrl in $adminUrls) {
    $parsedUrl = $null
    if (-not [uri]::TryCreate($adminUrl, [UriKind]::Absolute, [ref]$parsedUrl) -or
        $parsedUrl.Scheme -ne 'https' -or [string]::IsNullOrWhiteSpace($parsedUrl.Host)) {
        throw "Enter an absolute HTTPS SharePoint admin centre URL: $adminUrl"
    }
}

# No -User, -Visibility or -Archived filter: include all Teams returned to admin.
Connect-MicrosoftTeams -ErrorAction Stop | Out-Null
Write-Verbose 'Retrieving all Teams, including archived Teams.'
$teams = @(Get-Team -ErrorAction Stop | Sort-Object -Property DisplayName, GroupId)

# Read sites once per supplied geo, rather than issuing a site lookup per Team.
# A discovery failure stops the script before a CSV is written.
$sitesByGroupId = @{}
foreach ($adminUrl in $adminUrls) {
    Connect-SPOService -Url $adminUrl -ErrorAction Stop
    Write-Verbose "Retrieving group-connected sites from $adminUrl."
    $sites = @(Get-SPOSite -Limit All -GroupIdDefined $true -ErrorAction Stop)

    foreach ($site in $sites) {
        if ($site.Template -like 'TEAMCHANNEL#*' -or
            $site.Template -like 'REDIRECTSITE#*' -or
            -not $site.GroupId -or [guid]$site.GroupId -eq [guid]::Empty) {
            continue
        }
        if ([string]::IsNullOrWhiteSpace($site.Url)) {
            continue
        }

        $groupId = ([guid]$site.GroupId).ToString()
        if (-not $sitesByGroupId.ContainsKey($groupId)) {
            $sitesByGroupId[$groupId] = @()
        }
        $sitesByGroupId[$groupId] = @(
            @($sitesByGroupId[$groupId]) + @($site.Url) | Select-Object -Unique
        )
    }
}

$unresolvedCount = 0
$rows = @(foreach ($team in $teams) {
    $groupId = ([guid]$team.GroupId).ToString()
    $siteUrl = $null

    if ($sitesByGroupId.ContainsKey($groupId) -and
        @($sitesByGroupId[$groupId]).Count -eq 1) {
        $siteUrl = $sitesByGroupId[$groupId][0]
    }
    else {
        $unresolvedCount++
        Write-Warning "No unique main SharePoint site found for '$($team.DisplayName)' ($groupId). The Team is included with a blank URL. Check permissions, provisioning and geo coverage."
    }

    [pscustomobject][ordered]@{
        DisplayName       = $team.DisplayName
        GUID              = $groupId
        SharePointSiteUrl = $siteUrl
        PrivacyStatus     = $team.Visibility
    }
})

$parentDirectory = Split-Path -Path $outputPath -Parent
if (-not (Test-Path -LiteralPath $parentDirectory)) {
    New-Item -Path $parentDirectory -ItemType Directory -Force -ErrorAction Stop | Out-Null
}

if ($rows.Count -gt 0) {
    $rows | Export-Csv -LiteralPath $outputPath -NoTypeInformation -Encoding UTF8 -NoClobber -ErrorAction Stop
}
else {
    # Still produce a CSV with the correct header when no Teams are returned.
    '"DisplayName","GUID","SharePointSiteUrl","PrivacyStatus"' |
        Out-File -LiteralPath $outputPath -Encoding UTF8 -NoClobber -ErrorAction Stop
    Write-Warning 'No Teams were returned. Check your signed-in account and permissions if this is unexpected.'
}

Write-Information -MessageData (
    'Exported {0} Teams to {1}. Unresolved site URLs: {2}.' -f $rows.Count, $outputPath, $unresolvedCount
) -InformationAction Continue

Get-Item -LiteralPath $outputPath -ErrorAction Stop
