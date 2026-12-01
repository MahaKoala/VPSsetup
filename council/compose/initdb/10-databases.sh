#!/bin/bash
# Runs once on an empty Postgres volume. Role passwords are set by an operator afterwards with ALTER ROLE.
set -e
psql -v ON_ERROR_STOP=1 -U postgres <<'SQL'
CREATE ROLE paperclip LOGIN;
CREATE DATABASE paperclip OWNER paperclip;
CREATE ROLE litellm LOGIN;
CREATE DATABASE litellm OWNER litellm;
SQL
