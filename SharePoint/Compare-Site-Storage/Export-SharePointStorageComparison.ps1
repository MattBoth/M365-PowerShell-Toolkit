#Requires -Version 7.2
#Requires -Modules Microsoft.Graph.Authentication, Microsoft.Graph.Reports
<#
.SYNOPSIS
Compare SharePoint site storage values in two Microsoft Graph usage reports.
.DESCRIPTION
Downloads the latest D7 site usage detail report and a date-specific report
for 28 days ago (configurable). Matches rows by Site Id and exports reported
storage side by side, differences, source dates and comparison status.

Historical storage semantics are UNVERIFIED. A date-specific activity report
is not documented as a guaranteed historical storage snapshot. Differences
are reported values, not confirmed growth. Latest is not live storage.

Keeps both original CSVs and a run manifest in a unique output subdirectory.
Reads tenant reports only; does not modify settings or reporting privacy.
.PARAMETER DaysAgo
Requested prior report date is UTC today minus this value. Default 28;
allowed values 1-29, within Microsoft's documented recent report window.
.PARAMETER OutputDirectory
Parent for unique run folders. Defaults to output/ in the current directory.
.PARAMETER TenantId
Optional tenant ID or verified tenant domain, supplied at runtime for sign-in.
.EXAMPLE
.\Export-SharePointStorageComparison.ps1
.EXAMPLE
.\Export-SharePointStorageComparison.ps1 -DaysAgo 14 -OutputDirectory .\output
.NOTES
Install-Module Microsoft.Graph.Authentication -Scope CurrentUser
Install-Module Microsoft.Graph.Reports -Scope CurrentUser
Requires Reports.Read.All consent and a supported reporting role, such as
Reports Reader. An administrator may need to grant application consent.
This script targets the Microsoft Graph global service.
Site identifiers/URLs may be concealed by your tenant's report privacy setting.
It does not change that setting. Missing historical rows are not zero storage.
The Graph connection is left available in the current PowerShell process.

https://learn.microsoft.com/graph/api/reportroot-getsharepointsiteusagedetail
https://learn.microsoft.com/powershell/module/microsoft.graph.reports/get-mgreportsharepointsiteusagedetail
#>
[CmdletBinding()]
param (
    [ValidateRange(1, 29)]
    [int]$DaysAgo = 28,

    [ValidateNotNullOrEmpty()]
    [string]$OutputDirectory = (Join-Path (Get-Location).Path 'output'),

    [ValidateNotNullOrEmpty()]
    [string]$TenantId
)

Set-StrictMode -Version Latest

function Read-UsageReportIndex {
    param ([Parameter(Mandatory)][string]$Path)

    $records = @(Import-Csv -LiteralPath $Path -ErrorAction Stop)
    $index = @{}
    if ($records.Count -eq 0) {
        Write-Warning "Report has no site rows: $Path"
        return $index
    }

    foreach ($column in @('Site Id', 'Site URL', 'Report Refresh Date', 'Storage Used (Byte)', 'Is Deleted')) {
        if ($records[0].PSObject.Properties.Name -notcontains $column) {
            throw "Expected column '$column' is missing from $Path. No comparison was created."
        }
    }

    foreach ($record in $records) {
        $id = ([string]$record.'Site Id').Trim()
        if ([string]::IsNullOrWhiteSpace($id)) {
            throw "A row has no Site Id in $Path; it cannot be matched reliably."
        }
        if ($index.ContainsKey($id)) {
            throw "Duplicate Site Id '$id' in $Path; it cannot be matched uniquely."
        }
        $index[$id] = $record
    }
    return $index
}

function ConvertTo-StorageBytes {
    param ([AllowNull()][object]$Value)

    [long]$number = 0
    if ([long]::TryParse([string]$Value, [Globalization.NumberStyles]::Integer,
            [Globalization.CultureInfo]::InvariantCulture, [ref]$number) -and $number -ge 0) {
        return $number
    }
    # Missing or malformed values remain null, never zero.
    return $null
}

function ConvertTo-ReportDate {
    param ([AllowNull()][object]$Value)

    [datetime]$date = [datetime]::MinValue
    if ([datetime]::TryParse([string]$Value, [Globalization.CultureInfo]::InvariantCulture,
            [Globalization.DateTimeStyles]::None, [ref]$date)) {
        return $date.Date
    }
    return $null
}

$requestedDate = [datetime]::UtcNow.Date.AddDays(-$DaysAgo)
$connectParameters = @{
    Scopes       = @('Reports.Read.All')
    ContextScope = 'Process'
    NoWelcome    = $true
    ErrorAction  = 'Stop'
}
if ($TenantId) { $connectParameters.TenantId = $TenantId }
Connect-MgGraph @connectParameters

$parentPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputDirectory)
$runName = 'SharePoint-Storage-{0}-{1}' -f ([datetime]::UtcNow.ToString('yyyyMMdd-HHmmss')), ([guid]::NewGuid().ToString('N'))
$runPath = Join-Path $parentPath $runName
New-Item -Path $runPath -ItemType Directory -Force -ErrorAction Stop | Out-Null

$latestPath = Join-Path $runPath 'Latest.csv'
$previousPath = Join-Path $runPath ('Requested-{0}.csv' -f $requestedDate.ToString('yyyy-MM-dd'))
$comparisonPath = Join-Path $runPath 'Storage-Comparison.csv'
$manifestPath = Join-Path $runPath 'Run-Info.json'

Write-Warning 'Historical storage values are unverified. This comparison must not be treated as confirmed growth without independent validation.'

$manifest = [ordered]@{
    RetrievedAtUtc              = [datetime]::UtcNow.ToString('o')
    TenantId                    = (Get-MgContext -ErrorAction Stop).TenantId
    LatestRequestPeriod         = 'D7'
    PreviousRequestedDate       = $requestedDate.ToString('yyyy-MM-dd')
    RequestedDaysAgo            = $DaysAgo
    HistoricalStorageValidation = 'Unverified'
    Note                        = 'Latest is report data, not live storage. A date-specific report is not a guaranteed historical storage snapshot. Inspect raw reports and validate against independently saved values.'
    Status                      = 'Downloading'
}
$manifest | ConvertTo-Json | Set-Content -LiteralPath $manifestPath -Encoding utf8 -ErrorAction Stop

try {
    Get-MgReportSharePointSiteUsageDetail -Period D7 -OutFile $latestPath -ErrorAction Stop | Out-Null
    Get-MgReportSharePointSiteUsageDetail -Date $requestedDate -OutFile $previousPath -ErrorAction Stop | Out-Null
}
catch {
    $manifest.Status = 'DownloadFailed'
    $manifest | ConvertTo-Json | Set-Content -LiteralPath $manifestPath -Encoding utf8 -ErrorAction Stop
    throw "Could not download both reports. No comparison was created. Available source files are in '$runPath'. $($_.Exception.Message)"
}

try {
    $latest = Read-UsageReportIndex -Path $latestPath
    $previous = Read-UsageReportIndex -Path $previousPath
    $siteIds = @(@($latest.Keys) + @($previous.Keys) | Sort-Object -Unique)
    if ($siteIds.Count -eq 0) {
        throw "Both reports contain no site rows. No comparison was created. Inspect '$runPath'."
    }

    $results = @(foreach ($siteId in $siteIds) {
        $current = $latest[$siteId]
        $prior = $previous[$siteId]
        $currentBytes = $null; $priorBytes = $null
        $currentDate = $null; $priorDate = $null
        $currentUrl = $null; $priorUrl = $null
        $currentDeleted = $null; $priorDeleted = $null
        $currentGiB = $null; $priorGiB = $null
        $differenceGiB = $null; $differencePercent = $null
        $issues = [System.Collections.Generic.List[string]]::new()

        if ($null -ne $current) {
            $currentBytes = ConvertTo-StorageBytes $current.'Storage Used (Byte)'
            $currentDate = ConvertTo-ReportDate $current.'Report Refresh Date'
            $currentUrl = $current.'Site URL'
            $currentDeleted = $current.'Is Deleted'
        }
        else { $issues.Add('MissingFromLatestReport') }

        if ($null -ne $prior) {
            $priorBytes = ConvertTo-StorageBytes $prior.'Storage Used (Byte)'
            $priorDate = ConvertTo-ReportDate $prior.'Report Refresh Date'
            $priorUrl = $prior.'Site URL'
            $priorDeleted = $prior.'Is Deleted'
        }
        else { $issues.Add('MissingFromPreviousReport') }

        if ($null -ne $currentBytes) { $currentGiB = [math]::Round($currentBytes / 1GB, 4) }
        if ($null -ne $priorBytes) { $priorGiB = [math]::Round($priorBytes / 1GB, 4) }

        if ($null -ne $current -and $null -ne $prior) {
            if ($null -eq $currentBytes -or $null -eq $priorBytes) { $issues.Add('MissingOrInvalidStorage') }
            if ($null -eq $currentDate -or $null -eq $priorDate) {
                $issues.Add('MissingOrInvalidRefreshDate')
            }
            elseif ($priorDate -ge $currentDate) {
                $issues.Add('RefreshDatesNotChronological')
            }
            if ($issues.Count -eq 0) {
                # Differences are deliberately labelled as reported differences.
                $differenceGiB = [math]::Round(($currentBytes - $priorBytes) / 1GB, 4)
                if ($priorBytes -gt 0) {
                    $differencePercent = [math]::Round((($currentBytes - $priorBytes) / $priorBytes) * 100, 2)
                }
                else { $issues.Add('PercentageUndefinedZeroBaseline') }
            }
        }

        $siteUrl = $currentUrl
        if ([string]::IsNullOrWhiteSpace($siteUrl)) { $siteUrl = $priorUrl }
        if ($issues.Count -eq 0) { $issues.Add('ValuesComparedHistoricalStorageUnverified') }

        [pscustomobject][ordered]@{
            SiteId                      = $siteId
            SiteUrl                     = $siteUrl
            LatestSiteUrl               = $currentUrl
            PreviousSiteUrl             = $priorUrl
            PreviousRequestedDate       = $requestedDate.ToString('yyyy-MM-dd')
            LatestReportRefreshDate     = $(if ($null -ne $currentDate) { $currentDate.ToString('yyyy-MM-dd') })
            PreviousReportRefreshDate   = $(if ($null -ne $priorDate) { $priorDate.ToString('yyyy-MM-dd') })
            LatestStorageBytes          = $currentBytes
            PreviousReportStorageBytes  = $priorBytes
            LatestStorageGiB            = $currentGiB
            PreviousReportStorageGiB    = $priorGiB
            ReportedDifferenceGiB       = $differenceGiB
            ReportedDifferencePercent   = $differencePercent
            LatestIsDeleted             = $currentDeleted
            PreviousIsDeleted           = $priorDeleted
            ComparisonStatus            = $issues -join ';'
            HistoricalStorageValidation = 'Unverified'
        }
    })

    $results | Export-Csv -LiteralPath $comparisonPath -NoTypeInformation -Encoding utf8 -NoClobber -ErrorAction Stop
}
catch {
    $manifest.Status = 'ComparisonFailed'
    $manifest | ConvertTo-Json | Set-Content -LiteralPath $manifestPath -Encoding utf8 -ErrorAction Stop
    throw
}

$manifest.Status = 'ComparisonWritten'
$manifest['ComparedSiteCount'] = $results.Count
$manifest | ConvertTo-Json | Set-Content -LiteralPath $manifestPath -Encoding utf8 -ErrorAction Stop
Write-Information "Compared $($results.Count) site IDs. Reports and comparison: $runPath" -InformationAction Continue
Get-Item -LiteralPath $comparisonPath -ErrorAction Stop
