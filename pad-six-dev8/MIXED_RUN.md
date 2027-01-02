# DEV8.2 mixed runs and quiet approvals

## Start a test

1. Install [all six pages](START_HERE.md#install) together in a new classic flow. Keep earlier flows and their checkpoints separate. Start Main and choose Analyze for a read-only test.
2. Select Access Groups, Screening Questions, Job-Specific Questions and Screening Question Sets. Use a workbook with those sheets. Open the authorized Settings page in Chrome.
3. Test the API connection and verify the company. Enter the exact tenant ID from Settings and authorize the browser target. Review both identifiers before submitting.
4. Follow **run.html**. The run tab opens once and shows the current stage, recent activity, elapsed time and last update. The report and timing links appear as files become available. A stale indicator means there has been no recent update. Check PAD and the worker before restarting.

## Why a green connection can still block a preview

The previous selector required literal equality between the API company identifier and the browser tenant ID. The API may return a readable identifier while Settings shows a 24-character hexadecimal ID. The former generic error also covered other causes, so a screenshot alone cannot establish which check failed.

If the two differ, the same API credential must return an exact matching companyId from a read-only [Job Ad Fields request](https://developers.smartrecruiters.com/changelog/configuration-api-job-ad-fields-configuration). Use the lowercase hexadecimal ID from Settings. The browser guard independently checks the actual page. A company name, workbook field or manual assertion cannot establish a match.

For an identity mismatch, stop and verify the account and tab. For HTTP 403 or absent companyId, check API access or run API and browser modules separately, verifying each target. The selector now reports the failed check inline. Do not bypass the guard.

## Review without interruptions

**Action needed** and an orange tab icon signal a pending decision. Select **Resolve choices** or **Review plan** in the same tab. Workbook choices and write approvals have a 15-minute review window. Check the changes, then explicitly approve or decline. No approval occurs on timeout. A later review may be needed if earlier edits make new changes eligible.

There is no desktop notification, sound or PAD display message for a review. The browser can delay updates in a sleeping tab. Closing the tab leaves PAD running. To reopen it, open `%LOCALAPPDATA%\SR_Universal\Runs\<run ID>\run.html`. Keep the run folder private. It contains business data and a temporary local review link. A PAD crash can leave the last status on screen.

After an interrupted save, check the checkpoint, journal, report and target before retrying. Earlier changes can remain in place. See [recovery](REPLY_FIX.md).

## Evidence

- [Windows suite](results/windows.log) includes a four-module mixed Create preview with a synthetic credential and mocked company responses. The checks cover mismatch, unavailable proof, decline and explicit approval. The preview test sends no saves.
- [Mapped identity scenarios](results/mapped-roundtrip.log) exercise Access Groups with distinct API and browser IDs. The four modules are selected. The workbook supplies group rows. Run with SR_TEST_MAPPED=1 and `node tests/roundtrip.cjs access_groups`.
- [Regression tests](results/regression.tap), [large workbook](results/large.log), [lock recovery](results/reply-lock.log) and [PAD grammar](results/grammar.log) cover local behavior. Run `python tests/run-tab.py` with GUARD_CHROME pointing at Chrome to check the local tab with synthetic status.
- Native PAD execution with the extension and a live SmartRecruiters tenant still needs confirmation. Mock results cannot predict service permissions, network time or live saves.
