# Compare SharePoint Site Storage Reports

Use PowerShell and Microsoft Graph to export per-site storage values from the latest available usage report beside the values returned by a report requested for **28 days ago**.

**This is a comparison of reported values, not verified historical growth.** Microsoft documents date-specific activity reports, but does not explicitly guarantee that their storage fields are historical storage snapshots. Validate against independently saved measurements before treating a difference as growth. The latest usage report is also not a live storage measurement.

## Requirements

- PowerShell **7.2 or later**, using the `pwsh` executable. Use a currently supported PowerShell 7 release.
- `Microsoft.Graph.Authentication` and `Microsoft.Graph.Reports` modules.
- Delegated Microsoft Graph permission `Reports.Read.All`. An administrator may need to grant consent.
- A supported reporting role, such as **Reports Reader**, for the signed-in user. See [report API authorization](https://learn.microsoft.com/graph/reportroot-authorization).
- Microsoft Graph global service. The report endpoint is not available in the national clouds listed as unsupported in its API documentation.

Install modules once from PowerShell 7:

```powershell
Install-Module Microsoft.Graph.Authentication -Scope CurrentUser
Install-Module Microsoft.Graph.Reports -Scope CurrentUser
```

No real tenant identifiers or credentials are stored in the script. It does not change tenant settings or reporting privacy settings.

## Run

From the repository root in PowerShell 7:

```powershell
.\SharePoint\Compare-Site-Storage\Export-SharePointStorageComparison.ps1
```

The script connects to Graph interactively. It requests the previous report using **UTC today minus 28 days**, not 28 days before the latest report's refresh date. It preserves the requested date and both reported refresh dates so you can see the distinction.

To select a different lookback or output folder:

```powershell
.\SharePoint\Compare-Site-Storage\Export-SharePointStorageComparison.ps1 -DaysAgo 14 -OutputDirectory .\output
```

`-DaysAgo` accepts 1 through 29, within the documented recent date-request window. A supported date does not guarantee that the report or every site row is available.

To direct sign-in to a particular tenant without editing the script:

```powershell
$tenant = Read-Host 'Enter your tenant ID or verified domain'
.\SharePoint\Compare-Site-Storage\Export-SharePointStorageComparison.ps1 -TenantId $tenant
```

The connection uses process-scoped context and remains available until you disconnect or close that PowerShell process.

## Files produced

Each execution creates a unique folder under `output/` by default, relative to the current working directory. When run from the repository root, this is covered by the repository's `.gitignore`.

| File | Contents |
|---|---|
| `Latest.csv` | Original Graph site usage detail report requested with `-Period D7`. |
| `Requested-yyyy-MM-dd.csv` | Original Graph report requested for the prior date. |
| `Storage-Comparison.csv` | Site-by-site comparison. |
| `Run-Info.json` | Retrieval timestamp, tenant ID, requests, run status and historical validation limitation. |

The original files are retained for inspection. If either download fails, no comparison is written; any downloaded source file and the run manifest remain available. A schema or comparison failure also stops without fabricating a result and marks the manifest `ComparisonFailed`; the terminating PowerShell error identifies the failure.

Reports and the manifest contain tenant information. Keep them in an ignored output directory or another private local location.

## Comparison CSV

Sites are joined using **Site Id**, not URL. The output includes IDs present in either report, retaining sites missing from one side. URL changes therefore do not break matching when the reported ID remains stable.

| Column | Meaning |
|---|---|
| `SiteId` | Site identifier returned by Graph. |
| `SiteUrl` | Latest URL when available, otherwise the previous URL. |
| `LatestSiteUrl`, `PreviousSiteUrl` | URLs reported by the two sources. |
| `PreviousRequestedDate` | Date requested through Graph. This is not proof of the storage measurement date. |
| `LatestReportRefreshDate`, `PreviousReportRefreshDate` | Refresh dates from the source rows, retained separately from the requested date. |
| `LatestStorageBytes`, `PreviousReportStorageBytes` | Nonnegative integer storage values from each source. Missing or malformed values remain blank. |
| `LatestStorageGiB`, `PreviousReportStorageGiB` | Storage divided by 1,073,741,824, rounded to four decimal places. |
| `ReportedDifferenceGiB` | Latest minus previous reported storage, when comparison checks pass. |
| `ReportedDifferencePercent` | Difference divided by previous reported storage, multiplied by 100. Blank for a zero baseline. |
| `LatestIsDeleted`, `PreviousIsDeleted` | Deletion flags from the source reports. |
| `ComparisonStatus` | Missing data, date issues or other comparison conditions. |
| `HistoricalStorageValidation` | Always `Unverified`. Passing comparison checks does not validate historical storage semantics. |

Differences are calculated only when both rows have valid storage values and the prior refresh date is earlier than the latest refresh date. Same, missing or reversed dates suppress differences. Different refresh dates still do not prove that the storage values were measured on those dates, or exactly 28 days apart.

## Status values

| Status | Meaning |
|---|---|
| `ValuesComparedHistoricalStorageUnverified` | Basic data/date checks passed and differences were calculated; historical semantics remain unverified. |
| `MissingFromLatestReport` | The ID occurs only in the prior report. This alone does not establish deletion. |
| `MissingFromPreviousReport` | The ID occurs only in the latest report. This alone does not establish that it is new. |
| `MissingOrInvalidStorage` | A matched row lacks a valid nonnegative integer storage value. |
| `MissingOrInvalidRefreshDate` | A matched row lacks a parseable report refresh date. |
| `RefreshDatesNotChronological` | Prior refresh date is the same as or later than the latest date. |
| `PercentageUndefinedZeroBaseline` | The previous storage value is zero, so no percentage is calculated. A difference in GiB can still be shown. |

Multiple conditions are separated by semicolons. No missing value is converted into zero storage. An empty report on one side produces unmatched rows from the other side; two empty reports stop with an error. Missing or duplicate site IDs, or unexpected populated-report columns, stop matching rather than guessing.

## Coverage and validation

- These are usage reports, not a complete live site inventory. Coverage and freshness depend on Microsoft's reporting service.
- Your tenant may conceal site identifiers or URLs in usage reports. The script preserves returned values and does not change that setting. Concealed identifiers must remain stable between reports for matching to be meaningful.
- You may compare raw rows for a site with known storage changes against an independently saved historical export to assess whether the prior report provides useful historical storage data.
- For dependable long-term growth tracking, retain your own dated measurements and compare those snapshots. This script retains raw reports for that purpose, but does not automatically combine previous runs.
- Authentication, permission or report availability errors require resolving the returned error and rerunning; the script does not substitute another baseline date.

Cmdlets were checked against Microsoft documentation, and the code and README were reviewed for consistency. PowerShell is unavailable in the authoring environment, so parser/runtime tests and live-tenant tests have not been performed. No historical-storage behaviour has been validated against a tenant.

## References

- [Graph SharePoint site usage detail API](https://learn.microsoft.com/graph/api/reportroot-getsharepointsiteusagedetail)
- [Get-MgReportSharePointSiteUsageDetail](https://learn.microsoft.com/powershell/module/microsoft.graph.reports/get-mgreportsharepointsiteusagedetail)
- [Usage report API authorization](https://learn.microsoft.com/graph/reportroot-authorization)
- [SharePoint site usage report](https://learn.microsoft.com/microsoft-365/admin/activity-reports/sharepoint-site-usage-ww)
