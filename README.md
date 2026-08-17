# ColosseumBytes TinyCP Compatibility Layer

Compatibility and recovery layer for specific TinyCP 2.321.0 issues observed
on Ubuntu 20.04 with the validated Apache ESM package.

Current release: **1.0.1**

## Validated environment

- TinyCP 2.321.0
- Ubuntu 20.04.6 LTS
- Apache `apache2-bin 2.4.41-4ubuntu3.23+esm6`

> This project intentionally uses strict environment checks. Different TinyCP
> or Apache versions should be revalidated before using these workarounds.

## What this project addresses

The compatibility layer addresses three independently reproduced behaviors.

### 1. Apache / proxy_http2 compatibility

In the validated Apache ESM environment, `mod_proxy_http2.so` cannot be loaded
because of an unresolved symbol dependency.

TinyCP expects `proxy_http2` to appear as an available/enabled Apache module
before considering its Apache integration prepared.

The ColosseumBytes `apachectl` shim provides a compatibility view only for
TinyCP's `apachectl -M` inspection.

The incompatible `mod_proxy_http2.so` module itself is **not loaded**.

All other `apachectl` operations are delegated to the real system command.

### 2. TinyCP website Restore compatibility

During a reproduced TinyCP domain Restore operation, TinyCP invoked a command
equivalent to:

    tar -zcf <deleted-domain>/www.tar.gz -C <DocumentRoot>

That attempts to create an archive rather than extract the existing website
backup.

The ColosseumBytes `tar` shim recognizes only the validated TinyCP Restore
pattern, performs multiple safety checks, and translates that operation into
archive extraction.

All unrelated `tar` commands are delegated unchanged to `/usr/bin/tar`.

### 3. TinyCP Delete ghost cleanup

During reproduced domain deletion tests, TinyCP successfully created its
recovery archives and removed the domain metadata, but Apache configuration
for the deleted domain was recreated afterward.

This resulted in a ghost VirtualHost remaining active for a domain that TinyCP
otherwise considered deleted.

The ColosseumBytes ghost cleanup utility:

- defaults to `--scan`
- requires explicit `--apply` for changes
- refuses domains that still contain active TinyCP metadata
- validates TinyCP recovery archives
- validates domain identity
- refuses non-empty DocumentRoots
- refuses unexpected residual files and symbolic links
- quarantines residual configuration instead of deleting it
- validates Apache configuration before reload
- rolls back if Apache validation or reload fails
- preserves TinyCP recovery archives

Automatic ghost cleanup is intentionally **not enabled in version 1.0.1**.
Deletion cleanup remains an explicit `--scan` / `--apply` operation by design.

## Installation

Review the validated environment first:

    cat docs/VALIDATED-ENVIRONMENT.txt

Verify the package:

    ./verify-build.sh

Install:

    sudo ./install.sh

The installer performs environment and Apache checks before activation and
creates a rollback backup of the previous ColosseumBytes compatibility state.

## Health check

After installation:

    sudo colosseumbytes-tinycp-health

A healthy validated environment should end with:

    Errors   : 0
    Warnings : 0

    HEALTH STATUS: PASS

## Delete ghost cleanup

Scan only:

    sudo colosseumbytes-tinycp-ghost-cleanup --scan

Apply cleanup to fully validated candidates:

    sudo colosseumbytes-tinycp-ghost-cleanup --apply

Residual configuration is moved to quarantine rather than permanently deleted.

## Rollback

The installer preserves the previous compatibility state.

Rollback to the most recently recorded installation backup with:

    sudo colosseumbytes-tinycp-rollback

## Safety design

The project is intentionally conservative.

It does **not**:

- modify TinyCP binaries
- modify Apache binaries
- load the incompatible `mod_proxy_http2.so`
- require a TinyCP frontend JavaScript patch
- automatically delete domain data
- automatically process Delete ghosts in version 1.0.1

Compatibility wrappers are narrowly scoped and delegate unrelated operations
to the original system utilities.

## Project structure

    .
    ├── docs/
    │   └── VALIDATED-ENVIRONMENT.txt
    ├── lib/
    │   ├── apachectl
    │   └── tar
    ├── sbin/
    │   ├── colosseumbytes-tinycp-ghost-cleanup
    │   ├── colosseumbytes-tinycp-health
    │   └── colosseumbytes-tinycp-rollback
    ├── install.sh
    ├── verify-build.sh
    ├── MANIFEST.sha256
    └── VERSION

## Disclaimer

This project provides a compatibility workaround for specifically reproduced
software behavior. It is not affiliated with or endorsed by TinyCP, Canonical,
or the Apache Software Foundation.

Review the scripts and test them in an appropriate environment before using
them on production systems.

## Project

Developed and maintained by **ColosseumBytes**.
