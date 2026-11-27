# Export Microsoft 365 Users and Line Managers

Export all current Entra user accounts to CSV, including directory properties, the immediate line manager and **manager email**. The script connects to Microsoft Graph at startup and follows every user-results page.

Includes members, guests, disabled accounts and unlicensed accounts. Deleted users, service principals and organizational contacts are not exported as user rows. A manager can be a user or an organizational contact, depending on the directory relationship.

## Requirements

- PowerShell **7.2 or later**; use a currently supported PowerShell 7 release.
- Microsoft.Graph.Authentication module.
- Delegated **User.Read.All**, with administrator consent, for the signed-in organizational account.
- Microsoft Graph global service; this version uses graph.microsoft.com.

Install once in PowerShell 7:

```powershell
Install-Module Microsoft.Graph.Authentication -Scope CurrentUser
```

The script requests no write permissions. It does not change users, managers or tenant settings.

## Run

From the repository root:

```powershell
.\Entra\Export-M365-Users\Export-M365Users.ps1
```

Sign in when prompted. No real tenant details or credentials are embedded in the shared script.

Specify an output directory if needed:

```powershell
.\Entra\Export-M365-Users\Export-M365Users.ps1 -OutputDirectory .\output
```

To direct authentication to a specific tenant at runtime:

```powershell
$tenant = Read-Host 'Enter your tenant ID or verified domain'
.\Entra\Export-M365-Users\Export-M365Users.ps1 -TenantId $tenant
```

Graph context is process-scoped and remains connected until you disconnect or close the PowerShell process.

## Output

Each run creates a unique M365-Users-timestamp-GUID subfolder under output/ in the current working directory:

| File | Contents |
|---|---|
| Users.csv | Completed export, one row per returned user. |
| Run-Info.json | Tenant ID, timestamps, selected properties, processed user count, manager warning counts and run status. |
| Users.partial.csv | Only retained when a run fails before completion; not a complete inventory. |

When run from the repository root, output/ is ignored by Git. Keep generated exports private; they contain employee and directory information. No tenant exports are uploaded by this script.

Successful runs with no users create a header-only CSV and display a warning.

## Exported properties

This is a comprehensive, explicitly selected **directory user** export. It is not every property across Exchange, Teams, SharePoint and other Microsoft 365 workloads.

| Category | CSV columns |
|---|---|
| Identity | id, displayName, givenName, surname, userPrincipalName, mail, mailNickname |
| Account | userType, accountEnabled, createdDateTime, creationType, externalUserState, externalUserStateChangeDateTime |
| Employment | jobTitle, department, companyName, employeeId, employeeType, employeeHireDate, employeeOrgData, officeLocation |
| Contact | businessPhones, mobilePhone, faxNumber, otherMails, proxyAddresses |
| Address | streetAddress, city, state, postalCode, country, usageLocation |
| Language and age classification | preferredLanguage, ageGroup, consentProvidedForMinor, legalAgeGroupClassification |
| Identities and licensing | identities, assignedLicenses, assignedPlans, licenseAssignmentStates, provisionedPlans |
| On-premises sync | onPremisesSyncEnabled, onPremisesLastSyncDateTime, onPremisesImmutableId, onPremisesSamAccountName, onPremisesDomainName, onPremisesDistinguishedName, onPremisesUserPrincipalName, onPremisesSecurityIdentifier, onPremisesProvisioningErrors |
| Extension attributes | onPremisesExtensionAttributes, plus separate extensionAttribute1 through extensionAttribute15 columns |
| Password metadata | passwordPolicies, lastPasswordChangeDateTime. No passwords are exported. |
| Line manager | ManagerId, ManagerDisplayName, ManagerUserPrincipalName, **ManagerEmail**, ManagerObjectType, ManagerStatus |

**ManagerEmail** is the manager's Graph mail value. If it is unset, the email cell remains blank; ManagerUserPrincipalName is exported separately rather than assuming that a UPN is a deliverable mailbox address.

Arrays and complex objects are preserved as compressed JSON in CSV cells, preventing PowerShell object type names from appearing instead of their contents. For example, assignedLicenses contains SKU GUIDs and disabled service-plan GUIDs; it does not translate them into licence product names. Empty or unavailable fields remain blank; empty collections may be JSON arrays.

Sign-in activity and custom security attributes are deliberately excluded. Authentication methods, group memberships, direct reports, mailbox-specific properties, passwordProfile, open extensions and properties available only through individual-user requests are also outside this export.

## Manager status

| ManagerStatus | Meaning |
|---|---|
| Returned | The expanded manager has a display name. Individual fields such as email can still be empty. |
| NotAssigned | Graph returned a null manager relationship. |
| NotReturned | Graph omitted the expanded manager field; this is not assumed to mean no manager. |
| LimitedDetails | A manager relationship was returned without a display name, for example because of resource-type permission limits. |

Manager information is expanded with the user-list request, avoiding a separate manager request for every user. The immediate manager is exported, not the full management chain.

## Additional directory properties

Known directory/schema extension names, or other supported user-collection properties available with User.Read.All, can be requested by name:

```powershell
$propertyName = Read-Host 'Enter a supported Graph user property or known extension name'
.\Entra\Export-M365-Users\Export-M365Users.ps1 -AdditionalProperty $propertyName
```

Multiple names can be supplied as an array. Additional properties become CSV columns, with complex values stored as JSON. The script does not discover extension definitions or request extra scopes. An unsupported property or insufficient permission fails the request; the script does not silently drop requested fields.

## Errors and coverage

- Every Graph nextLink is followed, so the export is not limited to the first page.
- Users can change while the export runs; this is not a transactional directory backup.
- Microsoft Graph may have replication delays for recently changed users.
- Missing user IDs, unexpected response structure, authentication failures or page failures stop the run.
- A completed CSV is only named Users.csv after all pages succeed. Failed runs retain partial data and a Failed status in the manifest. A processed count on failure is diagnostic, not a guarantee of the number of rows successfully written.
- Manager information for resource types outside the granted permissions may be limited. The script reports that condition rather than requesting Directory.Read.All automatically.

## Validation

The Graph user-list and manager-expansion APIs were checked against Microsoft documentation. CSV fields, paging and error handling were reviewed. The execution environment is unavailable, so PowerShell syntax/runtime tests and live-tenant tests have not been performed.

## References

- [List users](https://learn.microsoft.com/graph/api/user-list)
- [User resource and properties](https://learn.microsoft.com/graph/api/resources/user)
- [Manager relationship and expansion](https://learn.microsoft.com/graph/api/user-list-manager)
- [Connect-MgGraph](https://learn.microsoft.com/powershell/module/microsoft.graph.authentication/connect-mggraph)
- [Invoke-MgGraphRequest](https://learn.microsoft.com/powershell/module/microsoft.graph.authentication/invoke-mggraphrequest)
