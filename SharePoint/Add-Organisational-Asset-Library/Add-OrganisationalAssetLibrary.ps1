#Requires -Version 5.1
#Requires -Modules Microsoft.Online.SharePoint.PowerShell
<#
.SYNOPSIS
Register an existing library as an organisational image or Office template library.
.DESCRIPTION
Prompts for a SharePoint admin centre URL, connects using SPO Management Shell,
then prompts for an existing document library's URL and a numbered asset-type
selection: ImageDocumentLibrary or OfficeTemplateLibrary.

Registers the library using Add-SPOOrgAssetsLibrary. Does not create a new
document library, upload content, change site permissions or write output files.
No real tenant details or credentials are embedded in this shared script.
.PARAMETER AdminUrl
Optional SharePoint admin centre URL. Prompts if omitted.
.EXAMPLE
.\Add-OrganisationalAssetLibrary.ps1
.EXAMPLE
.\Add-OrganisationalAssetLibrary.ps1 -WhatIf
.NOTES
Install prerequisite once:
Install-Module Microsoft.Online.SharePoint.PowerShell -Scope CurrentUser
Use an up-to-date module and a SharePoint Administrator account with the site
access required by Microsoft. All organisational asset libraries must use the
same site. Configure the required site/library permissions before running.

The underlying cmdlet may prompt about enabling a CDN. CdnType is not
overridden; Microsoft's documented default is Private. Native confirmations
are not suppressed. No thumbnail is configured.
The connection remains available after the script finishes.
https://learn.microsoft.com/powershell/module/microsoft.online.sharepoint.powershell/add-spoorgassetslibrary
#>
[CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'Medium')]
param (
    [ValidateNotNullOrEmpty()]
    [string]$AdminUrl
)

function Read-AbsoluteHttpsUrl {
    param ([string]$Prompt, [switch]$Library)

    while ($true) {
        $value = (Read-Host $Prompt).Trim()
        $uri = $null
        if (-not [uri]::TryCreate($value, [UriKind]::Absolute, [ref]$uri) -or
            $uri.Scheme -ne 'https' -or [string]::IsNullOrWhiteSpace($uri.Host) -or
            -not [string]::IsNullOrWhiteSpace($uri.UserInfo)) {
            Write-Warning 'Enter an absolute HTTPS SharePoint URL.'
            continue
        }
        if ($uri.Query -or $uri.Fragment -or ($Library -and $uri.AbsolutePath -match '\.aspx$')) {
            Write-Warning 'Enter the direct URL without a query string, fragment or library view page such as Forms/AllItems.aspx.'
            continue
        }
        return $value.TrimEnd('/')
    }
}

if (-not $AdminUrl) {
    $AdminUrl = Read-AbsoluteHttpsUrl -Prompt 'Enter your SharePoint admin centre URL'
}
else {
    $adminUri = $null
    if (-not [uri]::TryCreate($AdminUrl, [UriKind]::Absolute, [ref]$adminUri) -or
        $adminUri.Scheme -ne 'https' -or [string]::IsNullOrWhiteSpace($adminUri.Host) -or
        $adminUri.UserInfo -or $adminUri.Query -or $adminUri.Fragment) {
        throw 'AdminUrl must be an absolute HTTPS SharePoint admin centre URL.'
    }
}

Connect-SPOService -Url $AdminUrl -ErrorAction Stop

$libraryUrl = Read-AbsoluteHttpsUrl -Prompt 'Enter the existing document library URL' -Library

Write-Host ''
Write-Host 'Select the organisational asset library type:'
Write-Host '  1. ImageDocumentLibrary  - Images, logos and other image assets'
Write-Host '  2. OfficeTemplateLibrary - Word, Excel and PowerPoint templates'
$assetType = $null
while (-not $assetType) {
    $choice = (Read-Host 'Enter 1 or 2 (Q to cancel)').Trim()
    switch ($choice) {
        '1' { $assetType = 'ImageDocumentLibrary' }
        '2' { $assetType = 'OfficeTemplateLibrary' }
        'Q' { Write-Information 'Cancelled. No library was registered.' -InformationAction Continue; return }
        default { Write-Warning 'Choose 1 or 2, or Q to cancel.' }
    }
}

$action = "Register as $assetType using the cmdlet's default CDN configuration"
if ($PSCmdlet.ShouldProcess($libraryUrl, $action)) {
    Add-SPOOrgAssetsLibrary -LibraryUrl $libraryUrl -OrgAssetType $assetType -ErrorAction Stop
    Write-Information "Registration command completed for $libraryUrl ($assetType). Changes can take up to 24 hours to appear." -InformationAction Continue
}
