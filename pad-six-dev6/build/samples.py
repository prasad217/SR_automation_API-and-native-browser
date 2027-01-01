from pathlib import Path
from openpyxl import Workbook
from openpyxl.styles import Alignment,PatternFill,Font
from openpyxl.utils import get_column_letter
dest=Path(__file__).resolve().parents[1]/'samples'
dest.mkdir(exist_ok=True)
for num,mode,text in [(1,'Create','DEV trial. This is a sample information statement.'),(2,'Update','DEV trial. This information statement has been updated.')]:
 b=Workbook()
 ws=b.active;ws.title='Screening Questions'
 ws.sheet_view.showGridLines=False;ws.freeze_panes='B2'
 ws.append(['Question Name','Question Text','Question Type','Diversity','Question Category'])
 ws.append(['DEV6 Trial Q 59C281',text,'Information Text','No','Custom'])
 for i,w in enumerate([30,54,25,15,26],1):ws.column_dimensions[get_column_letter(i)].width=w
 for row in ws:
  for c in row:
   h=c.row==1
   c.font=Font(name='Calibri',size=12,bold=h,color='FFD342' if h else '172530')
   c.fill=PatternFill('solid',fgColor='161B22' if h else 'FFF1BC' if c.column==2 else 'EEF3F6')
   c.alignment=Alignment(wrap_text=True,vertical='center',indent=1)
 ws.row_dimensions[1].height=29;ws.row_dimensions[2].height=54
 b.save(dest/f'0{num}_{mode}.xlsx')
 ws.title='Job Specific Questions'
 ws['A2']='DEV6 Trial Job Q 59C281'
 b.save(dest/f'Job_0{num}_{mode}.xlsx')
 def sample(prefix,title,headers,row):
  wb=Workbook();sheet=wb.active;sheet.title=title;sheet.freeze_panes='B2';sheet.sheet_view.showGridLines=False
  sheet.append(headers);sheet.append(row)
  for i,col in enumerate(sheet.columns,1):
   sheet.column_dimensions[get_column_letter(i)].width=min(56,max(20,max(len(str(c.value)) for c in col)+5))
   for cell in col:
    ref=ws.cell(cell.row,min(cell.column,5))
    cell._style=None
    from copy import copy
    cell.font=copy(ref.font);cell.fill=copy(ref.fill);cell.alignment=copy(ref.alignment)
  sheet.row_dimensions[1].height=36;sheet.row_dimensions[2].height=58
  wb.save(dest/f'{prefix}_0{num}_{mode}.xlsx')
 sample('Set','Screening Question Sets',['Set Name','Question Name','Job Ad Type','Org Field: Country','Required','Active'],['DEV6 Trial Set 59C281','DEV6 Trial Q 59C281','Public','Fixtureland','Yes' if num==2 else 'No','No'])
 sample('Group','Access Groups',['Access Group Name','Description','Org Field: Country','Other Org Fields'],['DEV6 Trial Group 59C281','Synthetic restricted group','Fixtureland' if num==1 else 'Example Isles','All'])
 sample('Template','Communication Templates',['Communication Template Name','Template Type','Locale','Default Language','Email Subject','Email Body','Body Format','Apply to all org fields','Other org fields','Org Field: Country'],['DEV6 Trial Template 59C281','NORMAL_MESSAGE','en','Yes','Example '+str(num),text,'Plain text','No','All','Fixtureland'])
for op in ('Create','Update'):
 wb=Workbook();sheet=wb.active;sheet.title='API Bulk';sheet.freeze_panes='B2'
 sheet.append(['Module','Operation','Reference','Label','Parent','Category','Visible'])
 sheet.append(['Application Fields','Analyze','Trial Channel'])
 sheet.append(['Offer Properties','Analyze','contract/period'])
 sheet.append(['Application Field Values',op,'' if op=='Create' else 'option4','Demo East' if op=='Create' else 'Demo North','Trial Channel'])
 for col,width in zip('ABCDEFG',[32,18,27,25,25,17,14]):
  sheet.column_dimensions[col].width=width
  for cell in sheet[col]:
   h=cell.row==1
   cell.font=Font(name='Calibri',bold=h,color='FFCF22' if h else '17212B')
   cell.fill=PatternFill('solid',fgColor='171A21' if h else 'FFF1BC' if col in 'CDE' else 'EFF3F8')
   cell.alignment=Alignment(vertical='center',indent=1)
 for row in range(1,5):sheet.row_dimensions[row].height=27
 wb.save(dest/('API_Application_'+op+'.xlsx'))
