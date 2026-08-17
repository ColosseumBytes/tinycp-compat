# Security Policy

## Reporting a vulnerability

Please do not publish credentials, private server information, or exploitable
security details in a public issue.

When reporting a security-related problem, provide the minimum information
required to reproduce the issue and sanitize hostnames, IP addresses,
credentials, tokens, and private infrastructure details.

## Scope

This project provides narrowly scoped compatibility wrappers around system
utilities used by TinyCP.

The wrappers are designed to fail closed when their validated conditions are
not met.

Users should review all scripts before installation and validate compatibility
with their own operating system, TinyCP version, and Apache packages.
