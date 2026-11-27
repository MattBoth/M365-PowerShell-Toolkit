#Requires -Version 5.1
#Requires -Modules Microsoft.Online.SharePoint.PowerShell, MicrosoftTeams
<#
.SYNOPSIS
Change Workspace Privacy From Public to Private

Changes public Teams to private using a manually entered SharePoint site URL list.
.DESCRIPTION
Populate $SiteUrls below. The script prompts for your SharePoint admin centre
URL and connects to SharePoint Online and Teams. Sign in to THE SAME TENANT
for both services. Preview is the default; use -Apply
for updates. SPO resolves each site's group ID; Teams PowerShell reads and
updates the corresponding Team. No tenant details or credentials are embedded
in this shared template. Keep your populated copy and exports out of GitHub.

Use the main Team site's URL, not a private/shared channel site's URL.
Sites without a connected group are skipped. Already-private Teams are skipped.
If a group has no Team, or the Team cannot be read, its lookup failure is
reported and no update is attempted. Remaining URLs continue processing.
.PARAMETER Apply
Submit visibility changes. Without this switch, preview only.
.EXAMPLE
.\Set-WorkspacePrivacyToPrivate.ps1
.EXAMPLE
.\Set-WorkspacePrivacyToPrivate.ps1 -Apply -WhatIf
.EXAMPLE
.\Set-WorkspacePrivacyToPrivate.ps1 -Apply
.EXAMPLE
.\Set-WorkspacePrivacyToPrivate.ps1 -Apply |
    Export-Csv .\TeamVisibilityResults.csv -NoTypeInformation -Encoding UTF8
.NOTES
Prerequisites (install once):
Install-Module Microsoft.Online.SharePoint.PowerShell -Scope CurrentUser
Install-Module MicrosoftTeams -Scope CurrentUser

The script connects at startup. Use accounts with the required SharePoint and
Teams administrative permissions in the same tenant.

Changes Team visibility, not channel types. Existing membership is retained.
This is not a full audit of SharePoint permissions or sharing links.
Sensitivity labels or tenant policies may prevent changes.
UpdateSubmitted means Set-Team returned successfully; propagation may take time.
Run again in preview mode later to check current visibility.
Leaves the connections available after the script finishes.

Documentation:
https://learn.microsoft.com/powershell/module/microsoft.online.sharepoint.powershell/get-sposite
https://learn.microsoft.com/powershell/module/microsoftteams/get-team
https://learn.microsoft.com/powershell/module/microsoftteams/set-team
#>
[CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'Medium')]
param (
    [switch]$Apply
)

Set-StrictMode -Version Latest

# Connect to both services. Authentication is required even for a preview.
$adminUrl = Read-Host 'Enter your SharePoint admin centre URL'
Connect-SPOService -Url $adminUrl -ErrorAction Stop
# Do not let the script's -WhatIf prevent sign-in for read-only discovery.
Connect-MicrosoftTeams -WhatIf:$false -Confirm:$false -ErrorAction Stop | Out-Null

# ---------------------------------------------------------------------------
# ENTER YOUR SHAREPOINT SITE URLs HERE. One quoted URL per line.
# Uncomment the examples and replace them with your actual main Team site URLs.
# Keep this list empty in the public GitHub template.
# ---------------------------------------------------------------------------
$SiteUrls = @(
    # 'https://YOUR-TENANT.sharepoint.com/sites/ExampleTeamOne'
    # 'https://YOUR-TENANT.sharepoint.com/sites/ExampleTeamTwo'
)

$urls = @($SiteUrls | Where-Object {
    -not [string]::IsNullOrWhiteSpace($_)
} | ForEach-Object { $_.Trim().TrimEnd('/') } | Select-Object -Unique)

if ($urls.Count -eq 0) {
    throw 'Add at least one SharePoint site URL to $SiteUrls inside this script.'
}

foreach ($url in $urls) {
    $result = [ordered]@{
        TimestampUtc       = [DateTime]::UtcNow.ToString('o')
        SiteUrl            = $url
        DisplayName        = $null
        GroupId            = $null
        PreviousVisibility = $null
        TargetVisibility   = 'Private'
        Status             = 'Preview'
        Error              = $null
    }

    try {
        $uri = [uri]$url
        if (-not $uri.IsAbsoluteUri -or $uri.Scheme -ne 'https') {
            throw 'Enter an absolute HTTPS SharePoint site URL.'
        }

        $site = Get-SPOSite -Identity $url -ErrorAction Stop
        # Channel sites must not be used to target their parent Team.
        if ($site.Template -like 'TEAMCHANNEL#*') {
            $result.Status = 'SkippedChannelSite'
        }
        elseif (-not $site.GroupId -or [guid]$site.GroupId -eq [guid]::Empty) {
            $result.Status = 'SkippedNoConnectedGroup'
        }
        else {
            $groupId = ([guid]$site.GroupId).ToString()
            $result.GroupId = $groupId
            $teams = @(Get-Team -GroupId $groupId -ErrorAction Stop)
            if ($teams.Count -ne 1) {
                throw 'A single connected Team could not be retrieved. No change was made.'
            }
            $team = $teams[0]
            $result.DisplayName = $team.DisplayName
            $result.PreviousVisibility = $team.Visibility

            if ($team.Visibility -eq 'Private') {
                $result.Status = 'AlreadyPrivate'
            }
            elseif ($team.Visibility -ne 'Public') {
                $result.Status = 'SkippedVisibility'
            }
            elseif ($Apply) {
                $target = '{0} ({1}; {2})' -f $team.DisplayName, $groupId, $url
                if ($PSCmdlet.ShouldProcess($target, 'Change Team visibility to Private')) {
                    Set-Team -GroupId $groupId -Visibility Private -ErrorAction Stop | Out-Null
                    $result.Status = 'UpdateSubmitted'
                }
                else {
                    $result.Status = 'SkippedByShouldProcess'
                }
            }
        }
    }
    catch {
        $result.Status = 'Failed'
        $result.Error = $_.Exception.Message
        Write-Warning "Could not process '$url': $($_.Exception.Message)"
    }

    [pscustomobject]$result
}
