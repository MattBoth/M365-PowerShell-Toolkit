# Export All Teams and Workspace Privacy to CSV

Export a tenant's Microsoft Teams inventory with each Team's display name, GUID, main SharePoint site URL and privacy status. The script reads tenant settings and writes a local CSV; it does not change Teams or SharePoint settings.

## Requirements

- Windows PowerShell 5.1 is the intended starting environment. PowerShell 7 and other operating systems have not been validated for this script.
- `MicrosoftTeams` and `Microsoft.Online.SharePoint.PowerShell` modules.
- A Teams Administrator account for tenant-wide Teams discovery.
- A SharePoint Administrator account with the access required to enumerate the relevant sites. See Microsoft's [Get-SPOSite permission requirements](https://learn.microsoft.com/powershell/module/microsoft.online.sharepoint.powershell/get-sposite).
- Sign in to the **same tenant** for Teams and every SharePoint connection. Enumeration coverage depends on your accounts' permissions.

Install modules once:

```powershell
Install-Module MicrosoftTeams -Scope CurrentUser
Install-Module Microsoft.Online.SharePoint.PowerShell -Scope CurrentUser
```

## Run

Run from the repository root:

```powershell
.\Teams\Export-Teams-Inventory\Export-TeamsInventory.ps1
```

The script prompts for your SharePoint admin centre URL, then asks you to authenticate to Teams and SharePoint as required. There are no tenant IDs, credentials or real tenant URLs in the shared script.

By default, the CSV is saved as `output/Teams-Inventory-yyyyMMdd-HHmmss-fff.csv` beneath your current working directory. The output directory is created if necessary and is ignored by this repository's `.gitignore` when run from the repository root.

To specify an output location:

```powershell
.\Teams\Export-Teams-Inventory\Export-TeamsInventory.ps1 -CsvPath .\output\Teams-Inventory.csv
```

Existing files are not overwritten. Choose another filename for a subsequent run.

You can also supply the SharePoint admin URL at runtime:

```powershell
$adminUrl = Read-Host 'Enter your SharePoint admin centre URL'
.\Teams\Export-Teams-Inventory\Export-TeamsInventory.ps1 -SharePointAdminUrl $adminUrl
```

## CSV columns

| Column | Description |
|---|---|
| `DisplayName` | The Team's display name. |
| `GUID` | The Team's Microsoft 365 group ID, also used as its Team ID. |
| `SharePointSiteUrl` | The main Team site's URL, matched by group ID. Blank if it cannot be uniquely resolved. |
| `PrivacyStatus` | The visibility returned by Teams PowerShell, normally `Public` or `Private`. |

The report has one row per Team returned by `Get-Team`, sorted by display name and GUID. It includes archived Teams and applies no membership or visibility filter. Private/shared channel sites are excluded from the site mapping and are not reported as the main Team site. Microsoft 365 groups without Teams are not included.

## Multi-Geo tenants

SharePoint enumeration is scoped to the connected geo. To resolve sites in multiple geos, supply every relevant SharePoint geo admin centre URL. Enter the URLs at runtime rather than adding them to the shared script:

```powershell
$geoAdminUrls = @(
    (Read-Host 'Enter your primary SharePoint admin centre URL')
    (Read-Host 'Enter your satellite SharePoint admin centre URL')
)
.\Teams\Export-Teams-Inventory\Export-TeamsInventory.ps1 -SharePointAdminUrl $geoAdminUrls
```

Add further entries for additional geos. All URLs must belong to the same tenant. The script reads sites from each supplied geo, combining them by group ID.

## Missing URLs and errors

- Missing or ambiguous site matches produce warnings. The corresponding Teams remain in the CSV with blank site URLs.
- Check SharePoint permissions, geo coverage and site provisioning when a URL is blank. Site URLs are never guessed from Team names.
- A Teams or SharePoint authentication/discovery failure stops the script before a new report is written. Resolve the error and rerun.
- If no Teams are returned, the script writes a header-only CSV and warns you to check permissions if that result is unexpected.
- Deleted Teams and sites in the SharePoint recycle bin are not inventoried. Archived Teams are included, but a separately archived or unavailable SharePoint site may not resolve.
- Connections remain available after completion; SPO is connected to the last queried geo.

The script returns the exported file's `FileInfo` object and displays the Team count, report location and unresolved-URL count. Use `-Verbose` for discovery messages.

Reports contain tenant information. Keep them in an ignored output directory or another private local location.

## Validation

Cmdlets were checked against Microsoft documentation, and the code and documentation were reviewed for consistency. PowerShell is unavailable in the authoring environment, so syntax/runtime tests and live-tenant testing have not been performed.

## References

- [Get-Team](https://learn.microsoft.com/powershell/module/microsoftteams/get-team)
- [Connect-MicrosoftTeams](https://learn.microsoft.com/powershell/module/microsoftteams/connect-microsoftteams)
- [Get-SPOSite](https://learn.microsoft.com/powershell/module/microsoft.online.sharepoint.powershell/get-sposite)
- [Connect-SPOService](https://learn.microsoft.com/powershell/module/microsoft.online.sharepoint.powershell/connect-sposervice)
