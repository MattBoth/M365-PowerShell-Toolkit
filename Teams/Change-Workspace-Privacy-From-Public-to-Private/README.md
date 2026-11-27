# Change Workspace Privacy From Public to Private

Change selected public Microsoft Teams to private using a manually entered list of their main SharePoint site URLs.

The script connects to SharePoint Online and Teams at startup. SharePoint PowerShell resolves each site's connected group ID, then Teams PowerShell reads and updates that Team. Only listed sites are processed.

## Requirements

- Windows PowerShell 5.1 is the intended starting environment for these modules. Other environments have not been validated for this script.
- `Microsoft.Online.SharePoint.PowerShell` and `MicrosoftTeams` modules.
- Accounts with the required SharePoint and Teams administrative permissions. Use the same tenant for both connections.

Install the modules once:

```powershell
Install-Module Microsoft.Online.SharePoint.PowerShell -Scope CurrentUser
Install-Module MicrosoftTeams -Scope CurrentUser
```

## Configure

Keep a customised copy under the repository's ignored `local/` folder. Edit `$SiteUrls` inside that copy, removing the comment markers and replacing the example URLs:

```powershell
$SiteUrls = @(
    'https://YOUR-TENANT.sharepoint.com/sites/ExampleTeamOne'
    'https://YOUR-TENANT.sharepoint.com/sites/ExampleTeamTwo'
)
```

Use the main Team site URL. Private and shared channel site URLs are skipped.

## Run

Run these commands from the folder containing your configured script. At startup, enter your SharePoint admin centre URL and sign in to both services in the same tenant. A preview also requires sign-in.

Preview current visibility and proposed changes:

```powershell
.\Set-WorkspacePrivacyToPrivate.ps1
```

Exercise WhatIf behaviour:

```powershell
.\Set-WorkspacePrivacyToPrivate.ps1 -Apply -WhatIf
```

Submit changes:

```powershell
.\Set-WorkspacePrivacyToPrivate.ps1 -Apply
```

Optionally export the returned results to an existing output directory:

```powershell
.\Set-WorkspacePrivacyToPrivate.ps1 -Apply |
    Export-Csv -Path .\TeamVisibilityResults.csv -NoTypeInformation -Encoding UTF8
```

Keep exports outside tracked folders, for example under the ignored `output/` directory.

## Results

Each result contains the site URL, Team name, group ID, previous visibility, target visibility, UTC timestamp, status and any error message.

| Status | Meaning |
|---|---|
| `Preview` | The listed Team is public; an update would be attempted with `-Apply`. |
| `UpdateSubmitted` | The update command returned successfully. |
| `AlreadyPrivate` | No update needed. |
| `SkippedChannelSite` | A private/shared channel site was supplied. |
| `SkippedNoConnectedGroup` | The site has no connected Microsoft 365 group. |
| `SkippedVisibility` | Visibility was neither Public nor Private. |
| `SkippedByShouldProcess` | WhatIf or a declined confirmation prevented an update. |
| `Failed` | A lookup or update failed; inspect the error field. |

Failures are reported individually and processing continues with the remaining URLs.

## Behaviour and limitations

Existing Team membership is retained. Channel types are not changed. This script does not audit or remove separate SharePoint permissions or sharing links. Sensitivity labels or tenant policies may prevent an update.

`UpdateSubmitted` does not confirm that propagation has finished. Run in preview mode later to check visibility. Connections remain available after the script finishes.

## Validation

Reviewed against Microsoft cmdlet documentation. Not executed against a live tenant; PowerShell runtime testing has not been performed.

## References

- [Get-SPOSite](https://learn.microsoft.com/powershell/module/microsoft.online.sharepoint.powershell/get-sposite)
- [Get-Team](https://learn.microsoft.com/powershell/module/microsoftteams/get-team)
- [Set-Team](https://learn.microsoft.com/powershell/module/microsoftteams/set-team)
