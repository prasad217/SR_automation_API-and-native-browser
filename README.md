# Config Automation Studio 5.1 DEV6

[Download the Windows ZIP](Config_Automation_5_1_DEV6.zip) | [Installation guide](pad-six-dev6/START_HERE.md) | [Six PAD pages](pad-six-dev6/pages) | [Validation](pad-six-dev6/VALIDATION.md)

DEV6 is a development build for Power Automate Desktop. It includes reviewed Create and Update workflows. Use all six matching pages together in a fresh classic flow with Power Fx disabled.

## New API workflows

Open **API inventory and editor** for application fields, selection values and offer properties. Use an existing single-select field to create or rename options. The single-record editor and API Bulk worksheet both support these changes. Review and confirm the authenticated company before authorizing any change.

The [sample workbooks](pad-six-dev6/samples) contain synthetic references. Replace option4 with the ID returned by the corresponding Create before previewing the application value Update.

## Validation and limits

Windows offline tests cover the embedded runtime, 518 JavaScript regressions, 25 simulated module runs and application field workflows. Native PAD import, the Chrome extension and live tenant behavior remain unverified. Email template Update is experimental. Field definitions and offer properties are read-only. Offer template administration, job-specific question set administration, department edits and hiring process edits remain unavailable.

Archive SHA-256 is ae0abc85675a1eab5abf05c523ec03e07fe777e9d4b63f128283cd27a435d3ef.

## Earlier development builds

- [API 5.1 DEV2 Analyze-only](pad-six-api51/START_HERE.md)
- [API 4.4](pad-six-performance/README.md)
- [Earlier six-page build](pad-six)
- [Universal installation](pad-universal/START_HERE.md)
