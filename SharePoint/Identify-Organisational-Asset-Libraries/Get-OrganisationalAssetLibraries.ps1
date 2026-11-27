#Requires -Version 5.1
#Requires -Modules Microsoft.Online.SharePoint.PowerShell
<#
.SYNOPSIS
Identify all registered organisational asset libraries using SPO Management Shell.
.DESCRIPTION
Prompts for the SharePoint admin centre URL, connects interactively, and
displays the native Get-SPOOrgAssetsLibrary results. No CSV or other output
files are created. No tenant-specific details or credentials are embedded.

Reports registered organisational asset libraries, not every document library
containing logos, images or templates. Does not change tenant configuration.
.PARAMETER AdminUrl
Optional SharePoint admin centre URL supplied at runtime. Prompts if omitted.
.EXAMPLE
.\Get-OrganisationalAssetLibraries.ps1
.EXAMPLE
$adminUrl = Read-Host 'Enter your SharePoint admin centre URL'
.\Get-OrganisationalAssetLibraries.ps1 -AdminUrl $adminUrl
.NOTES
Install prerequisite once:
Install-Module Microsoft.Online.SharePoint.PowerShell -Scope CurrentUser

Use a SharePoint Administrator account. Windows PowerShell 5.1 on Windows
is the intended starting environment. Connection remains available afterwards.

https://learn.microsoft.com/powershell/module/microsoft.online.sharepoint.powershell/get-spoorgassetslibrary
#>
[CmdletBinding()]
param (
    [ValidateNotNullOrEmpty()]
    [string]$AdminUrl
)

if (-not $AdminUrl) {
    $AdminUrl = Read-Host 'Enter your SharePoint admin centre URL'
}

$parsedUrl = $null
if (-not [uri]::TryCreate($AdminUrl, [UriKind]::Absolute, [ref]$parsedUrl) -or
    $parsedUrl.Scheme -ne 'https' -or [string]::IsNullOrWhiteSpace($parsedUrl.Host)) {
    throw 'Enter an absolute HTTPS SharePoint admin centre URL.'
}

Connect-SPOService -Url $AdminUrl -ErrorAction Stop

# Preserve the native output, including site details and associated libraries.
Get-SPOOrgAssetsLibrary -ErrorAction Stop
