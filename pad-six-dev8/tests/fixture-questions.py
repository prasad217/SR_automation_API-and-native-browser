"""Generate anonymous test workbooks with the supplied column layout. Requires openpyxl."""
from pathlib import Path
from openpyxl import Workbook
from openpyxl.styles import Font
dest=Path(__file__).parent/'data'
w=Workbook()
s=w.active;s.title='Screening Questions'
j=w.create_sheet('Job Specific Questions')
for tab,extra in [(s,['SAP SF App Field Equivalent','Order','Field Type','Values (if applicable)','Diversity Question?','Decisions & Notes']), (j,['Field Type','Values (if applicable)','Decisions & Notes'])]:
 tab.merge_cells(start_row=1,start_column=1,end_row=1,end_column=8)
 tab.cell(1,1,tab.title)
 for i,h in enumerate(['IT1','IT2','IT3','Screening Question Name','Screening Question']+extra,1):tab.cell(3,i,h)
 for n in range(4,6 if tab==s else 22):
  tab.cell(n,4,('Screen ' if tab==s else 'Job ')+str(n));tab.cell(n,5,'Synthetic question '+str(n)+'?')
  if tab==s:
   tab.cell(n,8,'Dropdown - Single Select');tab.cell(n,9,'Yes,No' if n==4 else 'First,Second,Third')
  elif n<8:tab.cell(n,6,'Free Text')
for n in range(49):
 t=w.create_sheet('Auxiliary '+str(n+1));t['A1']='Synthetic unrelated material'
w.save(dest/'question-layout.xlsx')
w=Workbook();t=w.active;t.title='Screening Questions'
t.append(['Screening Question Name','Screening Question','Field Type','Question Category','Diversity Question?','Input Size','Decisions & Notes'])
t.append(['Pre-configured questions'])
t.append(['Protected','Prompt','Radio Button: Yes/No','','Yes','','Cannot modify'])
t.append(['Conflict','Prompt','Free Text','Custom'])
t.append(['Custom Application Screening Questions','','','','','','Decisions & Notes'])
t.append(['Retired','Old','Free Text'])
t['A6'].font=Font(strike=True)
t.append(['Retired wording','Old','Free Text'])
t['B7'].font=Font(strike=True)
t.append(['Custom blank','Test wording','Free Text','  '])
t.append(['Retain','Test wording','Free Text','Custom','Yes','Large'])
t.append(['Invalid','Test wording','Free Text','Other'])
t.append(['Explicit standard','Other wording','Free Text','Standard'])
t.append(['Missing type','Other wording',''])
t.append(['X'*102,'Long name','Free Text'])
w.save(dest/'question-sections.xlsx')
