# Config Automation Studio 5.1 DEV7

[Original DEV7 ZIP](Config_Automation_5_1_DEV7.zip) | [Six PAD pages](pad-six-dev7/pages) | [Installation guide](pad-six-dev7/START_HERE.md) | [Windows verification](DEV7_WINDOWS.md)

This branch is for DEV testing. It preserves the original ZIP, runtime and PAD pages. The Windows test adjustments are confined to four files in the extracted tests folder. The default branch and earlier builds are unchanged.

## Changes from DEV6

- When a verified screening question edit resolves a wording conflict, Update can refresh existing dependent sets in the same run. A second approval is required. Declining it preserves earlier saved edits.
- A resident PowerShell worker reuses a process for local operations. Large checkpoints use separately verified segments. The dashboard exposes timing data.
- The API editor distinguishes definite rejections from uncertain saves and respects server retry delays.

## Windows guidance

Start with a separate classic desktop flow and Power Fx off. Use all six pages together. During testing, the worker reply file was briefly locked while being replaced. For initial native testing, start PAD with the environment variable `SR_DISABLE_WORKER=1` to use the standalone path. Read the [Windows verification notes](DEV7_WINDOWS.md) before turning on the worker.

The offline tests use synthetic records. Native PAD import, extension attachment and live SmartRecruiters behavior remain unverified. Create and Update can save real changes after approval. The [operation matrix](pad-six-dev7/START_HERE.md#operation-coverage) describes the limits, including experimental email template Update and read-only application field definitions.

## Earlier builds

- [DEV6 installation and scope](pad-six-dev6/START_HERE.md)
- [DEV2 Analyze-only](pad-six-api51/START_HERE.md)
- [API 4.4](pad-six-performance/README.md)
- [Earlier six-page build](pad-six)
- [Universal installation](pad-universal/START_HERE.md)
