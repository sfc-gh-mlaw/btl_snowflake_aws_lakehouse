-- Snowflake x AWS Better Together for Lakehouse: read-only access to the public lab repo.
-- Run as ACCOUNTADMIN in a SQL worksheet before creating a Workspace from the repo, or from the
-- notebook's setup section. <lab_repo_url> is the repo's HTTPS clone URL (ending in .git);
-- <lab_repo_prefix> is the same URL without .git, so it allows both forms of the URL.
-- Public repo: no credentials, no secret. Snowflake can fetch but never push.
USE ROLE ACCOUNTADMIN;

CREATE API INTEGRATION IF NOT EXISTS BTL_GIT_API
  API_PROVIDER = git_https_api
  API_ALLOWED_PREFIXES = ('<lab_repo_prefix>')
  ALLOWED_AUTHENTICATION_SECRETS = none
  ENABLED = TRUE
  COMMENT = 'Better Together Lakehouse: read-only access to the public lab repo';
-- If BTL_GIT_API already existed (for example from an earlier run), make sure it allows this repo
ALTER API INTEGRATION BTL_GIT_API SET API_ALLOWED_PREFIXES = ('<lab_repo_prefix>');

CREATE DATABASE IF NOT EXISTS BTL_LAKEHOUSE
  COMMENT = 'Better Together Lakehouse: managed Iceberg dims, semantic view, agent, MCP server';
CREATE SCHEMA IF NOT EXISTS BTL_LAKEHOUSE.CURATED;

CREATE GIT REPOSITORY IF NOT EXISTS BTL_LAKEHOUSE.CURATED.BTL_LAB_REPO
  API_INTEGRATION = BTL_GIT_API
  ORIGIN = '<lab_repo_url>'
  COMMENT = 'Better Together Lakehouse: the lab files, read-only';

ALTER GIT REPOSITORY BTL_LAKEHOUSE.CURATED.BTL_LAB_REPO FETCH;

LIST @BTL_LAKEHOUSE.CURATED.BTL_LAB_REPO/branches/main/ PATTERN = '.*(README.md|prework.yaml|.ipynb|.sh|.py)';
