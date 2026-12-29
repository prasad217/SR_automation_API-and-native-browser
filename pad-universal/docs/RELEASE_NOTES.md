# v1.4.1-api3 • Review candidate
API1 provided the mixed PAD runtime. API2 added inventory. API3 adds master-assisted question binding, independent API access, detail and paged value lookup, and single-record configuration changes. API2's existing workbook routes remain separate from this editor.

Limits include one reviewed record per send, no concurrent vendor dispatch, no arbitrary dependency graph creation, no pause during a send and no bulk execution of the new editor operations. Start with existing active field parents. Review-only workbook modules remain gated. Unrecognized sheets may require extra parsing. The release directory uses 1.4.1-api3 while 1.3.3 is the retained checkpoint schema. A release tag requires approval and acceptance.
