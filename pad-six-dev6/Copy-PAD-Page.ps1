# Copies action text only. It does not import or execute a flow.
$ErrorActionPreference='Stop'
if([Threading.Thread]::CurrentThread.GetApartmentState() -ne 'STA'){throw 'Open Windows PowerShell in STA mode, then run the helper. Do not change company execution policies.'}
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
$root=$PSScriptRoot
$pages=@('RuntimeSetup','WorkbookReader','LibraryLookupEngine','DispatchRequest','ReportEngine','Main')
$manifest=Get-Content -LiteralPath (Join-Path $root 'SHA256SUMS.json') -Raw -Encoding UTF8|ConvertFrom-Json
$f=New-Object Windows.Forms.Form
$f.Text='Config Automation Studio API5.1 DEV6 - copy verified PAD page'
$f.Size=New-Object Drawing.Size(760,410)
$f.StartPosition='CenterScreen'
$label=New-Object Windows.Forms.Label
$label.SetBounds(20,20,695,100)
$label.Text='Use a separate classic Power Automate Desktop flow (Power Fx off). Copy the five complete subflows into matching blank action canvases. Paste MAIN into Main last. Each file is checked against the package manifest and the clipboard is read back before paste. No automatic import or execution.'
$f.Controls.Add($label)
$choice=New-Object Windows.Forms.ComboBox
$choice.DropDownStyle='DropDownList';$choice.SetBounds(20,145,695,28)
[void]$choice.Items.AddRange($pages);$choice.SelectedIndex=0;$f.Controls.Add($choice)
$status=New-Object Windows.Forms.Label
$status.SetBounds(20,240,695,120);$f.Controls.Add($status)
$copy=New-Object Windows.Forms.Button
$copy.Text='Copy entire selected page';$copy.SetBounds(20,200,275,32);$f.Controls.Add($copy)
$copy.Add_Click({
 try{
  $name=[string]$choice.SelectedItem
  if($name -cnotin $pages){throw 'Select a verified API5.1 DEV6 page.'}
  $relative='pages/'+$name+'.txt'
  $path=Join-Path $root $relative
  $pin=$manifest.PSObject.Properties[$relative].Value
  if(!$pin -or (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash.ToLowerInvariant() -cne $pin){throw 'Package manifest mismatch; do not paste this file.'}
  $text=[IO.File]::ReadAllText($path,[Text.Encoding]::UTF8).TrimStart([char]0xFEFF)
  if(!$text.Trim()){throw 'Page is empty.'}
  if($text -notmatch '# \[ControlRepository\]\[PowerAutomateDesktop\]'){throw 'Page is incomplete: ControlRepository footer missing.'}
  $data=New-Object Windows.Forms.DataObject
  $data.SetData([Windows.Forms.DataFormats]::UnicodeText,$false,$text)
  [Windows.Forms.Clipboard]::SetDataObject($data,$true,10,100)
  $actual=[Windows.Forms.Clipboard]::GetText([Windows.Forms.TextDataFormat]::UnicodeText)
  if(![string]::Equals($text,$actual,[StringComparison]::Ordinal)){throw 'Clipboard readback differs; do not paste. Use Notepad or ask IT about clipboard policies.'}
  $status.Text='Clipboard readback MATCHED ('+$text.Length+' characters). Click the matching empty PAD action canvas and press Ctrl+V. A matching clipboard does not prove PAD accepted the action schema.'
 }catch{$status.Text=$_.Exception.Message}
})
try{[void]$f.ShowDialog()}finally{$f.Dispose()}
