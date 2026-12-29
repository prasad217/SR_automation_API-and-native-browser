# Synthetic bulk input template
Create a new Excel sheet named **API Bulk**. Paste the following tab-separated rows into A1, then save as .xlsx. These are illustrative test names; use only an authorized disposable DEV company. The parent field is new, so the planner explicitly adds a separate activation step if it needs one. Blank columns are intentional.

```text
Module	Operation	Reference	Label	Parent	Category	Visible
Departments	Create		API4 TEST Finance
Departments	Create		API4 TEST Engineering
Job Fields	Create		API4 TEST Brand		job	Yes
Job Field Values	Create		API4 TEST Brand A	API4 TEST Brand
Job Field Values	Create		API4 TEST Brand B	API4 TEST Brand
Job Field Values	Create		API4 TEST Brand C	API4 TEST Brand
```

The fields are:

| Column | Required for |
|---|---|
| Module | Every row: Departments, Job Fields, Job Field Values, Hiring Processes |
| Operation | Every row: Create, Update, Activate, Analyze, where supported |
| Reference | Exact existing ID or exact unique name for Update, Activate, Analyze |
| Label | Create or rename |
| Parent | Job Field Values (exact parent field ID or name; name of a field created in this batch is allowed) |
| Category | Job Fields Create: job or organization |
| Visible | Job Fields Create: Yes/No or True/False |

Departments (Create, Analyze); Job Fields (Create, Update label, Activate, Analyze); Job Field Values (Create, Update label, Analyze); Hiring Processes (Analyze). Existing inactive parents require an explicit activation row for dependent creates; the system never silently activates an unrelated existing field.

Use one explicit header row, one configuration per data row. Existing workbooks with equivalent supported headers may be selected by worksheet and header row number. This new panel does not infer arbitrary customer-specific layouts. Hidden rows and unusable formula/struck cells follow the existing API3 exact-sheet reader. Preview identifies invalid rows by sheet and row number; rectify all invalid rows before approval.
