# Transfer test for API4.3

Use Copy raw file on MAIN_FAST_TEST.txt and paste into a blank Main in a separate classic PAD flow with Power Fx off. No other files to paste. Use only if workplace policy allows. Start with Analyze only in an authorized test environment and compare with an identical baseline workbook and module selection. This build retains write capability. Do not approve changes during timing tests. Keep existing checkpoints in their original flow. Never run both simultaneously.

Large browser responses are gzip compressed where beneficial and supported. The client binds compressed data to the pending nonce and checks the expanded length limit and SHA-256. While compression is pending the wrapper polls the existing result. For large REQUEST and OUTCOME messages the browser returns receipt IDs and PowerShell restores the matching response history from disk. The initial discovery, inventory refreshes, write and verification engine are unchanged. Disk checkpoints and uploads can still be large. TRANSFER_STATS in journal.jsonl records wireChars, plainChars and chunks. An inline result has zero extra chunks.

To reproduce, from this directory run python3 build.py then node verify.cjs with pwsh on PATH. The builder reads the parent MAIN_EMBEDDED.txt. Zip bytes may vary by zlib version. Tests use synthetic JS dispatch and tick results and real PowerShell packet generation, checkpoint processing and receipt checks. Native Windows PAD, Windows PowerShell 5.1 and live tenant acceptance are pending.

Published test file SHA-256 is 00dd78cc6dc6e573fcc5c9b9b4b756240eed458ad194869bec819480ec8eee07.
