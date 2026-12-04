# AWS dbt + Snowflake

This repository contains a dbt project that transforms Airbnb-style staging
data in Snowflake through bronze, silver, and gold layers. The dbt project is
under [`aws_dbt_snowflake_project/`](./aws_dbt_snowflake_project/). The Python
package at `src/` is currently a small scaffold; the data pipeline is run with
the dbt CLI, not with the Python console script.

## What the project does

The project reads three source relations from `AIRBNB.STAGING`:

- `LISTINGS`
- `HOSTS`
- `BOOKINGS`

It builds bronze ingestion models, silver transformations, a gold
one-big-table (OBT) model, ephemeral projections, dimension snapshots, and a
gold fact model.

```text
AIRBNB.STAGING
    |
    +--> bronze_listings  --> silver_listings  --+
    +--> bronze_hosts     --> silver_hosts     --+--> gold OBT
    +--> bronze_bookings  --> silver_bookings  --+       |
                                                        +--> ephemeral
                                                        |    bookings/hosts/listings
                                                        |
                                                        +--> dim_* snapshots
                                                               |
                                                               +--> gold fact
```

The OBT joins the silver relations using SQL table names. Those joins are
currently hard-coded in `models/gold/obt.sql`, rather than expressed with dbt
`ref()` calls. As a result, dbt does not infer that the OBT depends on the
silver models. Run the layers in order as shown in [Running the pipeline](#running-the-pipeline).

## Repository layout

```text
.
├── pyproject.toml                    # Python/uv project metadata
├── uv.lock                           # Locked Python dependencies
├── src/
│   ├── aws_dbt_snowflake/             # Package namespace scaffold
│   └── dbt_snowflake/                 # Placeholder console entry point
└── aws_dbt_snowflake_project/
    ├── dbt_project.yml                # dbt project name, paths, and model configs
    ├── profiles.yml                   # Local Snowflake profile; ignored by Git
    ├── models/
    │   ├── sources/sources.yml        # AIRBNB.STAGING source declarations
    │   ├── bronze/                    # Source-shaped incremental models
    │   ├── silver/                    # Business transformations
    │   └── gold/                      # OBT, fact, and ephemeral projections
    ├── snapshots/                     # YAML-defined dbt snapshots
    ├── macros/                        # Reusable Jinja/SQL macros
    ├── analyses/                      # Ad hoc analysis SQL
    ├── tests/                         # Data tests (currently no tests defined)
    ├── seeds/                         # CSV seed files (currently empty)
    ├── target/                        # Generated dbt output (ignored)
    └── logs/                          # Generated dbt logs (ignored)
```

The nested `aws_dbt_snowflake_project/README.md` is dbt's starter README.
This top-level README is the repository guide.

## Data models

Model SQL and source declarations are under
[`aws_dbt_snowflake_project/models/`](./aws_dbt_snowflake_project/models/).

### Sources

[`sources.yml`](./aws_dbt_snowflake_project/models/sources/sources.yml)
declares the `staging` source in database `AIRBNB`, schema `STAGING`. Models
refer to these relations using `source('staging', '<table>')`.

The declared source tables are `listings`, `hosts`, and `bookings`. The columns
available in Snowflake must match the columns used by the downstream models.
The source declaration names relations; it does not create or validate the
source tables.

### Bronze

Bronze models are source-shaped ingestion models:

| Model | Input | Current behavior |
| --- | --- | --- |
| `bronze_listings` | `source('staging', 'listings')` | Selects all source columns and uses `CREATED_AT` as an incremental watermark. |
| `bronze_hosts` | `source('staging', 'hosts')` | Selects all source columns and uses `CREATED_AT` as an incremental watermark. |
| `bronze_bookings` | `source('staging', 'bookings')` | Selects all source columns and uses `CREATED_AT` as an incremental watermark. |

On an initial build, `is_incremental()` is false and the models read the full
source. On subsequent incremental runs, each model filters for rows whose
`CREATED_AT` is greater than the maximum already stored in that model. The
source therefore needs a compatible `CREATED_AT` column. A strict `>` filter
can miss late-arriving rows whose timestamp is equal to or earlier than the
current maximum; review the watermark strategy if the source can deliver such
rows.

The project has folder-level configs in `dbt_project.yml`, plus model-level
configs in SQL and `models/bronze/properties.yml`. Model-level settings can
override folder defaults, so use `dbt ls --output json` to inspect the effective
configuration for a model.

### Silver

Silver models use incremental materialization and a business key:

| Model | Upstream model | Key | Transformations |
| --- | --- | --- | --- |
| `silver_listings` | `bronze_listings` | `listing_id` | Selects listing attributes, classifies `price_per_night` with the `tag` macro, and exposes the timestamp as `LISTING_CREATED_AT`. `on_schema_change='append_new_columns'` lets dbt append new query columns to an existing target when this model is run. |
| `silver_hosts` | `bronze_hosts` | `host_id` | Replaces spaces in host names with underscores and derives `RESPONSE_RATE_QUALITY` (`VERY GOOD`, `GOOD`, `FAIR`, or `POOR`) from `RESPONSE_RATE`; carries `CREATED_AT`. |
| `silver_bookings` | `bronze_bookings` | `BOOKING_ID` | Calculates `TOTAL_AMOUNT` as rounded nights times booking amount, plus cleaning and service fees. |

The current silver SQL expects the upstream bronze relations to contain the
selected columns. For example, `silver_listings` expects columns such as
`COUNTRY`, `ACCOMMODATES`, `BEDROOMS`, `BATHROOMS`, `PRICE_PER_NIGHT`, and
`CREATED_AT`. If the staging/bronze relation does not contain one of these
columns, Snowflake will fail with an invalid-identifier error; dbt cannot
create a downstream column from a field that is absent upstream.

Incremental model SQL changes do not immediately alter an already materialized
table. Run the silver model after adding a column. For `silver_listings`,
`append_new_columns` adds new columns while retaining existing ones. Other
incremental models currently use dbt's default schema-change behavior.

### Gold

`models/gold/obt.sql` produces the materialized one-big-table relation
`AIRBNB.GOLD.OBT` by joining:

- `AIRBNB.SILVER.SILVER_BOOKINGS`
- `AIRBNB.SILVER.SILVER_LISTINGS`
- `AIRBNB.SILVER.SILVER_HOSTS`

It selects all booking columns, listing and host attributes, and aliases the
host timestamp as `HOST_CREATED_AT`. The listing timestamp is exposed as
`LISTING_CREATED_AT`.

The OBT currently names its input relations as SQL strings. If a silver model
changes, rebuild that silver table before rebuilding `obt`; `dbt run
--select obt` alone does not build the silver models first.

The models under `models/gold/ephemeral/` are configured as `ephemeral`. They
are SQL snippets inlined into downstream models, not standalone Snowflake
tables:

| Model | Selected fields |
| --- | --- |
| `bookings` | Booking ID, booking date/status, and created timestamp |
| `hosts` | Host ID/name/since, superhost flag, response-rate quality, and `HOST_CREATED_AT` |
| `listings` | Listing ID, property/location attributes, price tag, and `LISTING_CREATED_AT` |

`models/gold/fact.sql` joins the OBT with the `DIM_LISTINGS`, `DIM_HOSTS`, and
`DIM_BOOKINGS` snapshot relations.

### Snapshots

The YAML files in `snapshots/` define three snapshots:

| Snapshot | Relation | Unique key | Timestamp column |
| --- | --- | --- | --- |
| `dim_bookings` | `ref('bookings')` | `booking_id` | `CREATED_AT` |
| `dim_hosts` | `ref('hosts')` | `host_id` | `HOST_CREATED_AT` |
| `dim_listings` | `ref('listings')` | `listing_id` | `LISTING_CREATED_AT` |

They use the timestamp strategy and set `dbt_valid_to_current` to
`to_date('9999-12-31')`. The timestamp strategy detects changes only when the
configured timestamp changes. If `CREATED_AT`/`*_CREATED_AT` is immutable,
use a true update timestamp or a check strategy to capture later changes.
Build the OBT before running snapshots, because their referenced ephemeral
models read from OBT.

## Snowflake and dbt configuration

The dbt project is named `aws_dbt_snowflake_project`; its profile name is also
`aws_dbt_snowflake_project`. The profile must be configured locally with a
Snowflake target that can access the `AIRBNB` database, the `STAGING`, `BRONZE`,
`SILVER`, and `GOLD` schemas, and the required warehouse/role.

Keep credentials in the local
`aws_dbt_snowflake_project/profiles.yml`, environment variables, or an approved
authentication mechanism. The profile file is ignored by Git and should not be
committed.

`dbt_project.yml` configures the standard resource paths and sets the intended
schemas for bronze, silver, and gold models. The
[`generate_schema_name` macro](./aws_dbt_snowflake_project/macros/generate_schema_name.sql)
uses a custom schema name as-is; otherwise it falls back to the profile's
target schema.

### Python dependencies

The root `pyproject.toml` requires Python 3.11 or newer and declares
`dbt-core>=1.12.7`. A compatible `dbt-snowflake` adapter is also required to
connect to Snowflake. The current `pyproject.toml` does not declare that
adapter, although `uv.lock` contains a `dbt-snowflake` package entry. For a
reproducible fresh environment, add the adapter as a project dependency (for
example, `uv add "dbt-snowflake>=1.12.5"`) and synchronize the lockfile with
`uv sync`. Verify that the installed dbt Core and adapter versions are
compatible with `dbt --version`.

The `aws-dbt-snowflake` Python console script is currently a placeholder that
prints a greeting. Use `dbt` commands to operate the data project.

## Setup

From the repository root:

1. Install Python 3.11+ and [uv](https://docs.astral.sh/uv/).
2. Ensure `dbt-core` and a compatible `dbt-snowflake` adapter are installed.
3. Configure `aws_dbt_snowflake_project/profiles.yml` with the profile name
   `aws_dbt_snowflake_project` and a Snowflake development target. Do not
   commit credentials.
4. Change to the dbt project directory:

   ```bash
   cd aws_dbt_snowflake_project
   ```

5. Check the connection and parse the project:

   ```bash
   dbt --version
   dbt debug --profiles-dir .
   dbt parse --profiles-dir .
   ```

`--profiles-dir .` tells dbt to read the local profile file in the dbt project
directory. If the profile is stored elsewhere, pass that directory instead.

## Running the pipeline

Run commands from `aws_dbt_snowflake_project/`. The sequence below is
intentional because the OBT uses hard-coded silver relation names rather than
dbt `ref()` dependencies:

```bash
# Build the source-shaped layer.
dbt run --select bronze_bookings bronze_hosts bronze_listings --profiles-dir .

# Build the transformed layer from bronze.
dbt run --select silver_bookings silver_hosts silver_listings --profiles-dir .

# Rebuild the OBT after its silver inputs are current.
dbt run --select obt --profiles-dir .

# Create/update snapshot history.
dbt snapshot --select dim_bookings dim_hosts dim_listings --profiles-dir .

# Build the fact table after OBT and snapshots exist.
dbt run --select fact --profiles-dir .
```

For a single model, use a selector such as:

```bash
dbt run --select silver_listings --profiles-dir .
dbt snapshot --select dim_listings --profiles-dir .
```

An incremental model with a changed query must be run to apply that change to
the warehouse. `--full-refresh` drops and recreates an incremental model's
target and should be used only when a full rebuild is intended. For the
additive listing-column change, the model's `append_new_columns` setting is
intended to add columns during a normal run.

## Useful commands

```bash
# Validate project configuration without running model SQL.
dbt parse --profiles-dir .

# Compile a model's Jinja and inspect the generated SQL.
dbt compile --select obt --profiles-dir .

# List recognized models or snapshots.
dbt ls --resource-type model --profiles-dir .
dbt ls --resource-type snapshot --profiles-dir .

# Preview a query/model (read-only query against Snowflake).
dbt show --select silver_listings --profiles-dir . --limit 5

# Run configured data tests (the tests directory is currently empty).
dbt test --profiles-dir .

# Remove local generated files under target/ and dbt_packages/.
dbt clean --profiles-dir .
```

`dbt compile` validates Jinja rendering and dbt references but does not prove
that every referenced Snowflake column exists. Use `dbt show` or run the model
to validate SQL against the live warehouse.

## Macros and analyses

Macros are in `macros/`:

- `multiply(a, b, precision)` returns a rounded multiplication expression.
- `tag(col)` classifies a numeric value as `LOW` (<100), `MEDIUM` (<200), or
  `HIGH`.
- `trimmer(column_name, node)` trims and uppercases its input.
- `generate_schema_name(custom_schema_name, node)` selects the configured
  schema name or the profile target schema.

`analyses/` contains ad hoc SQL that is compiled by dbt but is not materialized
as models. The `tests/` and `seeds/` directories are placeholders at present.

## Troubleshooting

### `dbt snapshot` says “Nothing to do”

Check that YAML snapshots are defined under `snapshots/` with a list item that
has a `name`, `relation`, and `config`. Confirm discovery with:

```bash
dbt ls --resource-type snapshot --profiles-dir .
```

### `invalid identifier`

Snowflake is resolving a column that does not exist on the referenced physical
relation. Compare the model's selected columns with the actual upstream schema.
Changes to SQL do not automatically update already materialized tables; run
upstream models before downstream models. For example, run `silver_listings`
before `obt` after adding `LISTING_CREATED_AT`.

### OBT still has stale columns

The OBT uses explicit physical relation names, so selecting only `obt` does
not rebuild `silver_listings`, `silver_hosts`, or `silver_bookings`. Run the
silver models first, then run `obt`.

### Artifacts and credentials

`target/`, `dbt_packages/`, dbt logs, Python bytecode, `.vscode/`, local
`profiles.yml`, and `.user.yml` are ignored by Git. Keep credentials and
generated files out of commits.
