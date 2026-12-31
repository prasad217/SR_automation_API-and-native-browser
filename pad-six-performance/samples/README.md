# API 4.4 sample workbook

Download the XLSX if permitted, or create a blank Excel workbook and paste the three TSV files into cell A1 of sheets named Screening Questions, Screening Question Sets and Access Groups. Use the exact sheet names. Save as XLSX.

Start in Analyze with Screening Questions selected only. The set and access-group sheets use example Country, New Zealand and Australia values. Replace them with exact active field and value labels from the approved TEST company. For sets, add explicit Org Field columns for every additional active organization field. Keep Active = No. Access groups are restricted by country; Other Org Fields = All explicitly includes remaining active fields. Review the permissions scope and do not assign test groups to users.

Expected sample records: 2 screening questions, 4 inactive sets, 2 access groups. The workbook data was parsed without issues. The synthetic browser engine created and independently verified six question/set records. Both group payloads resolved against mock fields. The local Windows workbook reader, Excel and live tenant checks were unavailable for this new file; native acceptance is pending.
