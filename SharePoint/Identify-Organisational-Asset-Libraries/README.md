# Identify Organisational Asset Libraries

Connect to SharePoint Online using **SPO Management Shell** and display all libraries registered as organisational asset libraries through **Get-SPOOrgAssetsLibrary**.

No CSV or other output files are created. The script does not change library registrations, CDN settings, permissions or any other tenant configuration.

## Requirements

- Windows PowerShell 5.1 on Windows is the intended starting environment.
- Microsoft.Online.SharePoint.PowerShell module.
- A SharePoint Administrator account.
- Your SharePoint admin centre URL, entered when prompted or supplied at runtime.

Install the module once:

```powershell
Install-Module Microsoft.Online.SharePoint.PowerShell -Scope CurrentUser
```

## Run

From the repository root:

```powershell
.\SharePoint\Identify-Organisational-Asset-Libraries\Get-OrganisationalAssetLibraries.ps1
```

Enter your SharePoint admin centre URL when prompted, then complete interactive sign-in.

Alternatively, supply the URL at runtime:

```powershell
$adminUrl = Read-Host 'Enter your SharePoint admin centre URL'
.\SharePoint\Identify-Organisational-Asset-Libraries\Get-OrganisationalAssetLibraries.ps1 -AdminUrl $adminUrl
```

The script leaves the SPO connection available after it finishes. No real tenant URLs or credentials are stored in the shared file.

## Results

The native cmdlet output is displayed without flattening or replacing its structure. Microsoft documents the following information:

| Information | Description |
|---|---|
| Asset site name and URL | The site where organisational assets are stored. |
| Library display name | The registered library's name. |
| Server-relative library URL | The library's path within SharePoint. |
| List ID | The library's GUID. |
| OrgAssetType | Registered asset type or types, as returned by SPO. |
| Thumbnail URL | Configured thumbnail, if any. |

All registered types returned by the cmdlet are retained; the script does not filter on asset type. If no asset libraries are registered, the native cmdlet's empty-result behaviour is preserved. Authentication and command errors stop execution and are not treated as an empty registration list.

This identifies **registered organisational asset libraries**. It does not search ordinary libraries for images, templates or other assets. For Multi-Geo, this wrapper makes one connection to the supplied admin endpoint and makes no additional cross-geo discovery calls.

## Minimal command sequence

For an ad hoc check, these are the core commands:

```powershell
$adminUrl = Read-Host 'Enter your SharePoint admin centre URL'
Connect-SPOService -Url $adminUrl -ErrorAction Stop
Get-SPOOrgAssetsLibrary -ErrorAction Stop
```

## Validation

The command and documented output were checked against Microsoft Learn. The execution environment is unavailable; PowerShell runtime and live-tenant testing have not been performed.

## References

- [Get-SPOOrgAssetsLibrary](https://learn.microsoft.com/powershell/module/microsoft.online.sharepoint.powershell/get-spoorgassetslibrary)
- [Create an organisation assets library](https://learn.microsoft.com/sharepoint/organization-assets-library)
- [Connect-SPOService](https://learn.microsoft.com/powershell/module/microsoft.online.sharepoint.powershell/connect-sposervice)
