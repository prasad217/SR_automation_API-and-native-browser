# API4.3 Single Main

For a new classic Power Automate Desktop flow with Power Fx disabled. Keep the existing flow intact.

1. Open [MAIN_FULL_PAGE.txt](MAIN_FULL_PAGE.txt), use **Copy raw file**, and paste once into an empty Main. No additional subflows are required. If PAD inserts nothing, try [MAIN_ScriptError.txt](MAIN_ScriptError.txt) in an empty Main instead.
2. Download [API43_Single_Main.zip](API43_Single_Main.zip) and extract it. Follow [START_HERE.txt](START_HERE.txt) to install the matching local runtime before execution. Keep all 14 runtime files together. No credentials belong in GitHub.
3. Start with one worker and a read-only preview in an authorized DEV environment. Resolve earlier checkpoints in their originating flow.

This folder is self-contained. Do not mix it with the older five-page workflow elsewhere in the repository. Offline syntax, clipboard text and synthetic transfer checks passed. Native Windows PAD import, Windows PowerShell 5.1 and live service testing remain pending.
