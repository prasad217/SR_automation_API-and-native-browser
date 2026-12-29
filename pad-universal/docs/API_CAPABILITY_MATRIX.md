# Public configuration contracts
Base https://api.smartrecruiters.com/configuration. Use OAuth client credentials from /identity/oauth/token or an approved API key. Request company_read, configuration_read and configuration_manage for writes, with appropriate system role and group restrictions. Scope alone cannot prove permission. All new write paths are development candidates.

| Resource | Methods relative to base | Evidence and boundaries |
|---|---|---|
| Company | GET /company | identifier and name, checked again before mutation |
| Departments | GET /departments, GET /departments/{id}, POST /departments | Create by label. Verify unique name and detail ID. |
| Job fields | GET /job-properties and /job-properties/{id}, POST collection, PATCH item, PUT item/activation | Create label, category job or organization, visible boolean. JSON Patch replace /label. Activate only. |
| Values | GET and POST /job-properties/{id}/values, PATCH /job-properties/{id}/values/{valueId} | Resolve existing active parent. Create label or replace /label. Re-read paginated collection. |
| Hiring processes | GET /hiring-processes and /hiring-processes/{id} | Resolve ID or exact name and show active and subStatuses. Read only. |
| Access groups | GET /access-groups, GET /access-groups/{id}, POST collection and PUT item | Existing restricted include criteria and independent verification. |
| Browser | Screening and job-specific questions, screening sets, limited communication template creation | Requires approved browser session and exact target. No automatic API failure fallback. |

Lists use content arrays. Nonpaged configuration lookups require a consistent totalFound. Value pages use pageSize 200, encoded pageId from nextPageId and a 100-page ceiling. Duplicate IDs and incomplete counts block writes. IDs outside the restricted character set require review. PATCH uses application/json-patch+json. Values are verified via their list. No deletes, deactivation, translations, dependency mutation or automatic creation of missing parents.

Research inputs include the historical API_COVERAGE.csv and official-reference-index.csv, Relay's captured configuration OpenAPI schema and https://developers.smartrecruiters.com/reference/overview with configurationdepartmentcreate-1 and configurationjob-propertiesvaluescreate-1. Historical catalog entries are not statements of implemented operations.
