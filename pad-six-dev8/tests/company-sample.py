"""Build the anonymous Access Groups integration fixture using openpyxl."""
from pathlib import Path
from openpyxl import Workbook
from openpyxl.styles import PatternFill,Font,Alignment
from openpyxl.comments import Comment
from openpyxl.utils import get_column_letter
w=Workbook();t=w.active;t.title='Access Groups';t.sheet_view.showGridLines=False
t.append(['Access Group Name','Description','Company ID','Company Name'])
for i in [1,2]:
 t.append(['Demo Team '+str(i),'Example for company '+str(1000+i),str(1000+i),'ABC Limited'])
t.append(['Demo Combined','Two companies in the same group','1001;1002','ABC Limited;ABC Limited'])
for c,width in enumerate([29,43,24,40],1):
 t.column_dimensions[get_column_letter(c)].width=width
for i,row in enumerate(t.rows):
 t.row_dimensions[i+1].height=30 if i else 34
 for j,x in enumerate(row):
  x.fill=PatternFill('solid',fgColor='232831' if i==0 else ('FFF3BF' if j==2 else ('F0F4F8' if i%2 else 'FFFFFF')))
  x.font=Font(name='Calibri',size=12,bold=(not i or j==2),color='FFD54A' if i==0 else '1E293B')
  x.alignment=Alignment(vertical='center',indent=1)
  if j==2:x.number_format='@'
t['A1'].comment=Comment('Synthetic example. Use a unique row per Access Group. Add all other required organization restrictions before use.','Config Automation Studio')
t['C1'].comment=Comment('Keep identifiers as text. Multiple IDs in a group need matching names in the same order.','Config Automation Studio')
t['D1'].comment=Comment('A display name may repeat. A different name for a matched ID blocks the group.','Config Automation Studio')
t.freeze_panes='B2';t.auto_filter.ref='A1:D4'
w.save(Path(__file__).resolve().parents[1]/'samples'/'Group_Company_Pairs.xlsx')
