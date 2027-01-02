from openpyxl import Workbook
from openpyxl.styles import Font,PatternFill,Alignment
from openpyxl.utils import get_column_letter
from pathlib import Path
w=Workbook();w.remove(w.active)
def sheet(name,headers,rows):
 t=w.create_sheet(name);t.sheet_view.showGridLines=False;t.freeze_panes='B2'
 t.append(headers)
 for row in rows:t.append(row)
 for i,row in enumerate(t.rows):
  t.row_dimensions[i+1].height=30 if not i else 25
  for c in row:
   c.fill=PatternFill('solid',fgColor='17191E' if not i else ('EFF4FC' if i%2 else 'FFFFFF'))
   c.font=Font(name='Calibri',size=11,bold=not i,color='FFDA58' if not i else '142332')
   c.alignment=Alignment(vertical='center',indent=1)
 for col in t.columns:t.column_dimensions[col[0].column_letter].width=max(16,max(len(str(c.value or '')) for c in col)+6)
 t.auto_filter.ref=t.dimensions
sheet('API Bulk',['Module','Operation','Reference','Label','Parent','Category','Visible'],[
 ['Departments','Create','','Demo Department'],['Job Fields','Create','','Demo Role','','job','Yes'],['Job Field Values','Create','','Demo Assistant','Demo Role'],['Hiring Processes','Analyze','Standard']])
sheet('Screening Questions',['Screening Question Name','Screening Question','Field Type','Values (if applicable)'],[['Trial question '+str(i),'Demo information '+str(i),'Information Text',''] for i in [1,2]])
sheet('Job Specific Questions',['Screening Question Name','Screening Question','Field Type'],[['Trial job '+str(i),'What is your test response '+str(i)+'?','Free Text'] for i in range(1,9)])
sheet('Screening Question Sets',['Set Name','Question Name','Job Ad Type','Org Field: Country','Required','Active'],[['Trial Set '+str(i),'Trial question '+str(q),'Public','Fixtureland '+str(i),'Yes','No'] for i in range(4) for q in [1,2]])
w.save(Path(__file__).resolve().parent.parent/'samples/Unified_DEV8.xlsx')
