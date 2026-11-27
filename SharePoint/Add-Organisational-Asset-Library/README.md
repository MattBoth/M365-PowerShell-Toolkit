# Add an Organisational Asset Library

Interactively register an **existing SharePoint document library** as either an image asset library or an Office template library using **SPO Management Shell**.

The script prompts for:

1. SharePoint admin centre URL, unless supplied through AdminUrl.
2. Existing document library URL.
3. One library type, using the numbered menu below.

| Choice | Type | Intended content |
|---|---|---|
| 1 | ImageDocumentLibrary | Images, logos and image assets. |
| 2 | OfficeTemplateLibrary | Word, Excel and PowerPoint templates. |

There are no other library-type options. No CSV or other output files are created.

## Requirements

- Windows PowerShell 5.1 on Windows is the intended starting environment.
- An up-to-date Microsoft.Online.SharePoint.PowerShell module.
- At least the SharePoint Administrator role, plus the site access required to register the library.
- An existing document library, configured with Microsoft's required permissions.
- All organisational asset libraries must reside on the same site. Microsoft documents a maximum of 30 per organisation.
- Configure Everyone except external users as visitors as described in Microsoft's setup guide. This script does not alter permissions.

Install the module once:

```powershell
Install-Module Microsoft.Online.SharePoint.PowerShell -Scope CurrentUser
```

If already installed, update it from a fresh PowerShell session as appropriate:

```powershell
Update-Module Microsoft.Online.SharePoint.PowerShell
```

## Run

From the repository root:

```powershell
.\SharePoint\Add-Organisational-Asset-Library\Add-OrganisationalAssetLibrary.ps1
```

Enter your admin centre URL and complete sign-in, then enter the direct library URL. Choose 1 or 2. Enter Q at the type-selection prompt to cancel without registering anything.

Use the actual document library path, for example a URL ending in /sites/Brand/Assets. Do not use a sharing link, folder URL or a library view URL ending in /Forms/AllItems.aspx. The script checks URL syntax and rejects view pages/query strings, but SharePoint validates whether the target is an eligible existing library.

### Preview

```powershell
.\SharePoint\Add-Organisational-Asset-Library\Add-OrganisationalAssetLibrary.ps1 -WhatIf
```

Preview still prompts for URLs and type and connects to SharePoint, but does not call the registration command. It does not validate that the library exists or that its permissions are suitable.

### Optional confirmation

```powershell
.\SharePoint\Add-Organisational-Asset-Library\Add-OrganisationalAssetLibrary.ps1 -Confirm
```

This requests confirmation at the script's registration step. The underlying SPO command can also display its own prompts.

## Registration behaviour

The script runs Add-SPOOrgAssetsLibrary using the entered LibraryUrl and selected OrgAssetType. It leaves CdnType and default-origin behaviour to the native cmdlet, and does not suppress native confirmation prompts. Microsoft's current documented CdnType default is Private; the cmdlet documentation also notes that manually configured private CDN is being deprecated. Review the linked documentation for current tenant behaviour.

Adding an asset library can enable CDN configuration. Read any prompts shown by SPO Management Shell before approving them.

This script registers a library; it does not create a new site or document library, upload assets, assign permissions, configure a thumbnail, or update an existing registration. An ineligible, inaccessible or already registered target may cause the native command to fail; errors stop execution.

The success message means the registration command returned successfully. Visibility in SharePoint or Office can take up to 24 hours. Required template formats are .dotx for Word, .xltx for Excel and .potx for PowerPoint.

The SPO connection remains available after the script finishes. No real tenant URLs or credentials are embedded in the shared script.

## Check registrations

After running, inspect registrations using:

```powershell
Get-SPOOrgAssetsLibrary
```

## Validation

The cmdlet, type names and setup requirements were checked against Microsoft documentation. The execution environment is unavailable; PowerShell runtime tests and live-tenant registration tests have not been performed.

## References

- [Add-SPOOrgAssetsLibrary](https://learn.microsoft.com/powershell/module/microsoft.online.sharepoint.powershell/add-spoorgassetslibrary)
- [Create an organisation assets library](https://learn.microsoft.com/sharepoint/organization-assets-library)
- [Get-SPOOrgAssetsLibrary](https://learn.microsoft.com/powershell/module/microsoft.online.sharepoint.powershell/get-spoorgassetslibrary)
