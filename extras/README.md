# Extras: optional follow-ons after the 45-minute lab

None of these are part of the timed lab. Each one builds on the objects it leaves behind. Run them before cleanup.

| Topic | What to try | Notes |
|---|---|---|
| Snowsight point-and-click setup for S3 Tables | **Catalog** » **Connections** in Snowsight: the UI flow creates its own S3 Tables catalog integration and writable catalog-linked database, and guides you through its IAM role and trust setup | In the dry run it didn't offer to reuse `BTL_S3T_CAT_INT`, so it's an alternative to the SQL in Phases 1 and 3, not a replacement for part of them. It needs its own IAM trust entry |
| Live two-way round trip | In Athena, `INSERT` a row into `coffeerus_raw.calendar`, then re-run the Snowflake count on `BTL_RAW_CLD`. It shows 1,001 once the catalog-linked database syncs (30 s by default) | Shows that a new Iceberg snapshot is visible to the other engine with no reload |
| Governance boundary | Add a masking policy on a `BTL_RAW_CLD` column, then compare the result in Snowflake and in Athena | Horizon policies apply to queries through Snowflake. Athena reads the same files under IAM / Lake Formation |
| More golden questions | Add verified queries to `BTL_SALES_SV` (for example, net revenue by channel and season) and ask them from Quick or AgentCore | Keep every verified query checked against SQL over `BTL_RAW_CLD` |
| Production identity for AgentCore | Replace the lab's authentication policy (`ENFORCED_NOT_REQUIRED`) with a network policy for the AgentCore egress IPs, or with OAuth client credentials | The lab relaxes the network-policy requirement for one service user only |

For the full CoffeeRUs open lakehouse, see the internal `openlakehouse-aws-snowflake` repo. It covers SageMaker over Horizon IRC, Iceberg v3 and the longer 95-minute lab.
