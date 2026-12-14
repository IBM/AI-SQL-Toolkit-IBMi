# Install and security scripts

These scripts secure an AI SQL Toolkit install. They are **not** built by `make`
(the build only reads `src/`). Run them yourself, in this order.

**Status: not yet tested on a live system. Review them before use.**

```mermaid
flowchart TD
    A["01 create owner profile"] --> B["gmake (build)"]
    B --> C["02 set ownership"]
    C --> D["03 grant users"]
    C --> E["03b grant admins"]
    D --> F["04 secure library"]
    E --> F
```

| Step | Script | When |
|---|---|---|
| 1 | `01_create_owner_profile.sql` | Once, **before** the build |
| 2 | `02_set_ownership.sql` | After every build |
| 3 | `03_grant_users.sql` | After every build; edit `v_grantee` first |
| 3b | `03b_grant_admins.sql` | After every build; edit `v_grantee` first |
| 4 | `04_secure_library.sql` | After the first build |
| - | `90_uninstall.sql` | Only to remove the toolkit; both confirmations default to `NO` |

Run each one with:

```
RUNSQLSTM SRCSTMF('install/<script>.sql') COMMIT(*NONE) NAMING(*SQL)
```

Why they are needed:

- `CONF` holds each user's API keys. Row access control (`src/conf_rcac.sql`) lets
  only the profile `AISQLTKT` see all rows. The admin procedures run as their
  owner, so a locked-down `AISQLTKT` profile must own them.
- The 8 admin procedures can read **every** user's keys. They are granted only
  by `03b_grant_admins.sql`, never by `03_grant_users.sql`.
- API keys are stored as **plain text** in `CONF`. Row access control limits who
  can read them, but they are not encrypted.

See the documentation page "Installation and security" for details.
