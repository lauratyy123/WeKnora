-- Apply once to an empty UTF8 database in PG compatibility mode.
-- Requires the poc700 package with uuid-ossp and pg_trgm (see migrations/opengauss.md).
-- Vector and BM25 are built into openGauss.
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";
CREATE EXTENSION IF NOT EXISTS pg_trgm;

-- Only used to derive advisory lock keys inside this dedicated WeKnora DB.
-- Its values are not PostgreSQL hash values.
CREATE FUNCTION public.hashtextextended(text,bigint) RETURNS bigint
LANGUAGE SQL IMMUTABLE STRICT AS $$
 SELECT (pg_catalog.hashtext($1)::bigint << 32) |
 (pg_catalog.hashtext($2::text || ':' || $1)::bigint & 4294967295::bigint)
$$;
CREATE TABLE "agent_collaborations" (
  id character varying(36) NOT NULL,
  tenant_id bigint NOT NULL,
  user_id character varying(64) NOT NULL,
  session_id character varying(36) NOT NULL,
  status character varying(32) NOT NULL,
  version bigint NOT NULL,
  data text NOT NULL,
  updated_at timestamp with time zone NOT NULL,
  CONSTRAINT "agent_collaborations_pkey" PRIMARY KEY (id)
);
CREATE TABLE "agent_grants" (
  id character varying(36) NOT NULL,
  tenant_id bigint NOT NULL,
  user_id character varying(128) NOT NULL,
  scope character varying(16) NOT NULL,
  scope_id character varying(64) NOT NULL,
  grant_key character varying(512) NOT NULL,
  label text,
  binding_hash character varying(64) DEFAULT ''::character varying NOT NULL,
  risk character varying(16) DEFAULT 'write'::character varying NOT NULL,
  prompt_id character varying(36),
  created_at timestamp with time zone NOT NULL,
  updated_at timestamp with time zone NOT NULL,
  last_used_at timestamp with time zone,
  expires_at timestamp with time zone,
  revoked_at timestamp with time zone,
  CONSTRAINT "agent_grants_pkey" PRIMARY KEY (id)
);
CREATE TABLE "agent_prompts" (
  id character varying(36) NOT NULL,
  tenant_id bigint NOT NULL,
  user_id character varying(512) DEFAULT ''::character varying NOT NULL,
  session_id character varying(36) NOT NULL,
  assistant_message_id character varying(36) DEFAULT ''::character varying NOT NULL,
  request_id character varying(128) DEFAULT ''::character varying NOT NULL,
  kind character varying(32) NOT NULL,
  tool_call_id character varying(255) DEFAULT ''::character varying NOT NULL,
  suspendable boolean DEFAULT false NOT NULL,
  request jsonb,
  response jsonb,
  status character varying(32) NOT NULL,
  close_reason text DEFAULT ''::text NOT NULL,
  resolved_by character varying(512) DEFAULT ''::character varying NOT NULL,
  resolved_at timestamp with time zone,
  owner_instance character varying(64) DEFAULT ''::character varying NOT NULL,
  lease_until timestamp with time zone,
  expires_at timestamp with time zone,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  updated_at timestamp with time zone DEFAULT now() NOT NULL,
  CONSTRAINT "agent_prompts_pkey" PRIMARY KEY (id)
);
CREATE TABLE "agent_run_suspensions" (
  assistant_message_id character varying(36) NOT NULL,
  tenant_id bigint NOT NULL,
  session_id character varying(36) NOT NULL,
  prompt_id character varying(36) NOT NULL,
  snapshot_version integer NOT NULL,
  snapshot jsonb NOT NULL,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  updated_at timestamp with time zone DEFAULT now() NOT NULL,
  CONSTRAINT "agent_run_suspensions_pkey" PRIMARY KEY (assistant_message_id)
);
CREATE TABLE "agent_shares" (
  id character varying(36) DEFAULT uuid_generate_v4()::text NOT NULL,
  agent_id character varying(36) NOT NULL,
  organization_id character varying(36) NOT NULL,
  shared_by_user_id character varying(36) NOT NULL,
  source_tenant_id integer NOT NULL,
  permission character varying(32) DEFAULT 'viewer'::character varying NOT NULL,
  created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
  updated_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
  deleted_at timestamp with time zone,
  CONSTRAINT "agent_shares_pkey" PRIMARY KEY (id)
);
CREATE TABLE "audit_logs" (
  id bigserial NOT NULL,
  tenant_id bigint NOT NULL,
  actor_user_id character varying(64) DEFAULT ''::character varying NOT NULL,
  actor_role character varying(32) DEFAULT ''::character varying NOT NULL,
  action character varying(64) NOT NULL,
  target_type character varying(32) DEFAULT ''::character varying NOT NULL,
  target_id character varying(64) DEFAULT ''::character varying NOT NULL,
  target_user_id character varying(36) DEFAULT ''::character varying NOT NULL,
  request_path character varying(512) DEFAULT ''::character varying NOT NULL,
  request_method character varying(16) DEFAULT ''::character varying NOT NULL,
  outcome character varying(16) DEFAULT 'success'::character varying NOT NULL,
  details jsonb DEFAULT '{}'::jsonb NOT NULL,
  created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
  scope_type character varying(32) DEFAULT ''::character varying NOT NULL,
  scope_id character varying(64) DEFAULT ''::character varying NOT NULL,
  CONSTRAINT "audit_logs_pkey" PRIMARY KEY (id)
);
CREATE TABLE "auth_tokens" (
  id character varying(36) DEFAULT uuid_generate_v4()::text NOT NULL,
  user_id character varying(36) NOT NULL,
  token text NOT NULL,
  token_type character varying(50) NOT NULL,
  expires_at timestamp with time zone NOT NULL,
  is_revoked boolean DEFAULT false NOT NULL,
  created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
  updated_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "auth_tokens_pkey" PRIMARY KEY (id)
);
CREATE TABLE "automation_runs" (
  id character varying(36) NOT NULL,
  automation_id character varying(36) NOT NULL,
  tenant_id bigint NOT NULL,
  scheduled_at timestamp with time zone NOT NULL,
  trigger_kind character varying(16) NOT NULL,
  status character varying(32) NOT NULL,
  session_id character varying(36) DEFAULT ''::character varying NOT NULL,
  user_message_id character varying(36) DEFAULT ''::character varying NOT NULL,
  assistant_message_id character varying(36) DEFAULT ''::character varying NOT NULL,
  owner character varying(36) DEFAULT ''::character varying NOT NULL,
  lease_until timestamp with time zone,
  pending_prompt_id character varying(36) DEFAULT ''::character varying NOT NULL,
  resume boolean DEFAULT false NOT NULL,
  cancel_requested boolean DEFAULT false NOT NULL,
  answer text DEFAULT ''::text NOT NULL,
  error text DEFAULT ''::text NOT NULL,
  usage text,
  started_at timestamp with time zone,
  finished_at timestamp with time zone,
  created_at timestamp with time zone NOT NULL,
  updated_at timestamp with time zone NOT NULL,
  execution_duration_ms bigint DEFAULT 0 NOT NULL,
  CONSTRAINT "automation_runs_pkey" PRIMARY KEY (id)
);
CREATE TABLE "automations" (
  id character varying(36) NOT NULL,
  tenant_id bigint NOT NULL,
  owner_user_id character varying(36) NOT NULL,
  name character varying(255) NOT NULL,
  description text,
  enabled boolean DEFAULT true NOT NULL,
  instruction text NOT NULL,
  trigger_config text NOT NULL,
  session_mode character varying(16) DEFAULT 'per_run'::character varying NOT NULL,
  persistent_session_id character varying(36) DEFAULT ''::character varying NOT NULL,
  carry_last_result boolean DEFAULT false NOT NULL,
  misfire_policy character varying(16) DEFAULT 'skip'::character varying NOT NULL,
  overlap_policy character varying(16) DEFAULT 'skip'::character varying NOT NULL,
  access_level character varying(16) DEFAULT 'confirm'::character varying NOT NULL,
  approval_timeout_minutes integer DEFAULT 1440 NOT NULL,
  limits text DEFAULT '{}'::text NOT NULL,
  notify_on_success boolean DEFAULT false NOT NULL,
  next_run_at timestamp with time zone,
  last_run_at timestamp with time zone,
  last_success_at timestamp with time zone,
  last_run_status character varying(32) DEFAULT ''::character varying NOT NULL,
  consecutive_failures integer DEFAULT 0 NOT NULL,
  paused_reason text DEFAULT ''::text NOT NULL,
  version bigint DEFAULT 0 NOT NULL,
  created_at timestamp with time zone NOT NULL,
  updated_at timestamp with time zone NOT NULL,
  deleted_at timestamp with time zone,
  model_id character varying(64) DEFAULT ''::character varying NOT NULL,
  CONSTRAINT "automations_pkey" PRIMARY KEY (id)
);
CREATE TABLE "browser_devices" (
  scope_key character varying(32) NOT NULL,
  id character varying(32) NOT NULL,
  tenant bigint NOT NULL,
  "user" character varying(36) NOT NULL,
  label character varying(100) NOT NULL,
  token_hash character varying(64) NOT NULL,
  previous_hash character varying(64) DEFAULT ''::character varying NOT NULL,
  previous_until timestamp with time zone NOT NULL,
  expires_at timestamp with time zone NOT NULL,
  renew_after timestamp with time zone NOT NULL,
  created_at timestamp with time zone NOT NULL,
  last_seen_at timestamp with time zone NOT NULL,
  revoked_at timestamp with time zone,
  owner character varying(32) DEFAULT ''::character varying NOT NULL,
  owner_url character varying(500) DEFAULT ''::character varying NOT NULL,
  lease_key character varying(32) DEFAULT ''::character varying NOT NULL,
  lease_until timestamp with time zone NOT NULL,
  CONSTRAINT "browser_devices_pkey" PRIMARY KEY (scope_key),
  CONSTRAINT "browser_devices_id_key" UNIQUE (id),
  CONSTRAINT "browser_devices_token_hash_key" UNIQUE (token_hash)
);
CREATE TABLE "browser_pairings" (
  scope_key character varying(32) NOT NULL,
  token_hash character varying(64) NOT NULL,
  tenant bigint NOT NULL,
  "user" character varying(36) NOT NULL,
  expires_at timestamp with time zone NOT NULL,
  CONSTRAINT "browser_pairings_pkey" PRIMARY KEY (scope_key),
  CONSTRAINT "browser_pairings_token_hash_key" UNIQUE (token_hash)
);
CREATE TABLE "browser_task_interruptions" (
  scope_key character varying(32) NOT NULL,
  session character varying(36) NOT NULL,
  CONSTRAINT "browser_task_interruptions_pkey" PRIMARY KEY (scope_key, session)
);
CREATE TABLE "chunk_images" (
  chunk_id character varying(36) NOT NULL,
  image_index integer NOT NULL,
  tenant_id bigint NOT NULL,
  knowledge_base_id character varying(36) NOT NULL,
  knowledge_id character varying(36) NOT NULL,
  chunk_type character varying(20) DEFAULT ''::character varying NOT NULL,
  image_key text NOT NULL,
  url text DEFAULT ''::text NOT NULL,
  original_url text DEFAULT ''::text NOT NULL,
  caption text DEFAULT ''::text NOT NULL,
  ocr_text text DEFAULT ''::text NOT NULL,
  attrs jsonb DEFAULT '{}'::jsonb NOT NULL,
  is_enabled boolean DEFAULT true NOT NULL,
  status integer DEFAULT 0 NOT NULL,
  created_at timestamp with time zone,
  updated_at timestamp with time zone,
  CONSTRAINT "chunk_images_pkey" PRIMARY KEY (chunk_id, image_index)
);
CREATE TABLE "chunk_revisions" (
  id character varying(36) NOT NULL,
  tenant_id bigint NOT NULL,
  knowledge_base_id character varying(36) NOT NULL,
  knowledge_id character varying(36) NOT NULL,
  chunk_id character varying(36) NOT NULL,
  revision integer NOT NULL,
  content text DEFAULT ''::text NOT NULL,
  is_enabled boolean DEFAULT true NOT NULL,
  editor_id character varying(64) DEFAULT ''::character varying NOT NULL,
  edit_source character varying(16) DEFAULT 'user'::character varying NOT NULL,
  edited_at timestamp with time zone DEFAULT now() NOT NULL,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  CONSTRAINT "chunk_revisions_pkey" PRIMARY KEY (id)
);
CREATE TABLE "chunks" (
  id character varying(36) DEFAULT uuid_generate_v4()::text NOT NULL,
  tenant_id integer NOT NULL,
  knowledge_base_id character varying(36) NOT NULL,
  knowledge_id character varying(36) NOT NULL,
  content text NOT NULL,
  chunk_index integer NOT NULL,
  is_enabled boolean DEFAULT true NOT NULL,
  start_at integer NOT NULL,
  end_at integer NOT NULL,
  pre_chunk_id character varying(36),
  next_chunk_id character varying(36),
  chunk_type character varying(20) DEFAULT 'text'::character varying NOT NULL,
  parent_chunk_id character varying(36),
  image_info text,
  relation_chunks jsonb,
  indirect_relation_chunks jsonb,
  created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
  updated_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
  deleted_at timestamp with time zone,
  metadata jsonb,
  tag_id character varying(36),
  status integer DEFAULT 0 NOT NULL,
  content_hash character varying(64),
  flags integer DEFAULT 1 NOT NULL,
  seq_id bigserial NOT NULL,
  video_info text,
  source_content text DEFAULT ''::text NOT NULL,
  content_revision integer DEFAULT 0 NOT NULL,
  index_status character varying(16) DEFAULT 'ready'::character varying NOT NULL,
  last_editor_id character varying(64) DEFAULT ''::character varying NOT NULL,
  context_header text DEFAULT ''::text NOT NULL,
  source_locators jsonb,
  CONSTRAINT "chunks_pkey" PRIMARY KEY (id)
);
CREATE TABLE "credential_vault_items" (
  id character varying(36) NOT NULL,
  tenant_id bigint NOT NULL,
  user_id character varying(128) NOT NULL,
  kind character varying(16) DEFAULT 'login'::character varying NOT NULL,
  title character varying(200) NOT NULL,
  site character varying(255) NOT NULL,
  domains jsonb DEFAULT '[]'::jsonb NOT NULL,
  username character varying(256) NOT NULL,
  secret_ciphertext text NOT NULL,
  last_used_at timestamp with time zone,
  created_at timestamp with time zone NOT NULL,
  updated_at timestamp with time zone NOT NULL,
  deleted_at timestamp with time zone,
  CONSTRAINT "credential_vault_items_pkey" PRIMARY KEY (id)
);
CREATE TABLE "custom_agents" (
  id character varying(36) DEFAULT uuid_generate_v4()::text NOT NULL,
  name character varying(255) NOT NULL,
  description text,
  avatar character varying(64),
  is_builtin boolean DEFAULT false NOT NULL,
  tenant_id integer NOT NULL,
  created_by character varying(36),
  config jsonb DEFAULT '{}'::jsonb NOT NULL,
  created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
  updated_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
  deleted_at timestamp with time zone,
  runnable_by_viewer boolean DEFAULT true NOT NULL,
  CONSTRAINT "custom_agents_pkey" PRIMARY KEY (id, tenant_id)
);
CREATE TABLE "data_sources" (
  id character varying(36) NOT NULL,
  tenant_id bigint NOT NULL,
  knowledge_base_id character varying(36) NOT NULL,
  name character varying(255) NOT NULL,
  type character varying(50) NOT NULL,
  config jsonb,
  sync_schedule character varying(100),
  sync_mode character varying(20) DEFAULT 'incremental'::character varying,
  status character varying(32) DEFAULT 'active'::character varying,
  conflict_strategy character varying(32) DEFAULT 'overwrite'::character varying,
  sync_deletions boolean DEFAULT true,
  last_sync_at timestamp without time zone,
  last_sync_cursor jsonb,
  last_sync_result jsonb,
  error_message text,
  sync_log_retention_days integer DEFAULT 30,
  created_at timestamp without time zone DEFAULT CURRENT_TIMESTAMP,
  updated_at timestamp without time zone DEFAULT CURRENT_TIMESTAMP,
  deleted_at timestamp without time zone,
  CONSTRAINT "data_sources_pkey" PRIMARY KEY (id)
);
CREATE TABLE "embed_channels" (
  id character varying(36) DEFAULT uuid_generate_v4()::text NOT NULL,
  tenant_id bigint NOT NULL,
  agent_id character varying(36) DEFAULT 'builtin-quick-answer'::character varying NOT NULL,
  name character varying(255) DEFAULT ''::character varying NOT NULL,
  enabled boolean DEFAULT true NOT NULL,
  publish_token character varying(64) DEFAULT ''::character varying NOT NULL,
  allowed_origins jsonb DEFAULT '[]'::jsonb NOT NULL,
  welcome_message text DEFAULT ''::text NOT NULL,
  rate_limit_per_minute integer DEFAULT 30 NOT NULL,
  rate_limit_per_day integer DEFAULT 10000 NOT NULL,
  primary_color character varying(32) DEFAULT ''::character varying NOT NULL,
  page_title character varying(255) DEFAULT ''::character varying NOT NULL,
  header_title_mode character varying(32) DEFAULT 'channel'::character varying NOT NULL,
  show_suggested_questions boolean DEFAULT true NOT NULL,
  widget_position character varying(32) DEFAULT 'bottom-right'::character varying NOT NULL,
  allow_web_search boolean DEFAULT false NOT NULL,
  allow_memory boolean DEFAULT false NOT NULL,
  allow_file_upload boolean DEFAULT false NOT NULL,
  default_locale character varying(16) DEFAULT ''::character varying NOT NULL,
  webhook_url character varying(512) DEFAULT ''::character varying NOT NULL,
  webhook_secret character varying(128) DEFAULT ''::character varying NOT NULL,
  created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
  updated_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
  deleted_at timestamp with time zone,
  CONSTRAINT "embed_channels_pkey" PRIMARY KEY (id)
);
CREATE TABLE "fork_snapshot_leases" (
  snapshot_id character varying(128) NOT NULL,
  tenant_id bigint DEFAULT 0 NOT NULL,
  sandbox_config_id character varying(36) DEFAULT ''::character varying NOT NULL,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  CONSTRAINT "fork_snapshot_leases_pkey" PRIMARY KEY (snapshot_id)
);
CREATE TABLE "im_channel_sessions" (
  id character varying(36) DEFAULT uuid_generate_v4()::text NOT NULL,
  platform character varying(20) NOT NULL,
  user_id character varying(128) NOT NULL,
  chat_id character varying(128) DEFAULT ''::character varying NOT NULL,
  session_id character varying(36) NOT NULL,
  tenant_id bigint NOT NULL,
  agent_id character varying(36) DEFAULT ''::character varying,
  status character varying(20) DEFAULT 'active'::character varying NOT NULL,
  metadata jsonb DEFAULT '{}'::jsonb,
  created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
  updated_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
  deleted_at timestamp with time zone,
  im_channel_id character varying(36) DEFAULT ''::character varying,
  thread_id character varying(128) DEFAULT ''::character varying NOT NULL,
  CONSTRAINT "im_channel_sessions_pkey" PRIMARY KEY (id)
);
CREATE TABLE "im_channels" (
  id character varying(36) DEFAULT uuid_generate_v4()::text NOT NULL,
  tenant_id bigint NOT NULL,
  agent_id character varying(36) NOT NULL,
  platform character varying(20) NOT NULL,
  name character varying(255) DEFAULT ''::character varying NOT NULL,
  enabled boolean DEFAULT true NOT NULL,
  mode character varying(20) DEFAULT 'websocket'::character varying NOT NULL,
  output_mode character varying(20) DEFAULT 'stream'::character varying NOT NULL,
  credentials jsonb DEFAULT '{}'::jsonb NOT NULL,
  created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
  updated_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
  deleted_at timestamp with time zone,
  knowledge_base_id character varying(36) DEFAULT ''::character varying,
  bot_identity character varying(255) DEFAULT ''::character varying NOT NULL,
  session_mode character varying(20) DEFAULT 'user'::character varying NOT NULL,
  locale character varying(16) DEFAULT ''::character varying NOT NULL,
  CONSTRAINT "im_channels_pkey" PRIMARY KEY (id),
  CONSTRAINT "chk_im_channels_session_mode" CHECK (((session_mode)::text = ANY ((ARRAY['user'::character varying, 'thread'::character varying])::text[])))
);
CREATE TABLE "kb_shares" (
  id character varying(36) DEFAULT uuid_generate_v4()::text NOT NULL,
  knowledge_base_id character varying(36) NOT NULL,
  organization_id character varying(36) NOT NULL,
  shared_by_user_id character varying(36) NOT NULL,
  source_tenant_id integer NOT NULL,
  permission character varying(32) DEFAULT 'viewer'::character varying NOT NULL,
  created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
  updated_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
  deleted_at timestamp with time zone,
  CONSTRAINT "kb_shares_pkey" PRIMARY KEY (id)
);
CREATE TABLE "knowledge_bases" (
  id character varying(36) DEFAULT uuid_generate_v4()::text NOT NULL,
  name character varying(255) NOT NULL,
  description text,
  tenant_id integer NOT NULL,
  chunking_config jsonb DEFAULT '{"chunk_size": 512, "chunk_overlap": 50, "split_markers": ["\n\n", "\n", "。"], "keep_separator": true}'::jsonb NOT NULL,
  image_processing_config jsonb DEFAULT '{"model_id": "", "enable_multimodal": false}'::jsonb NOT NULL,
  embedding_model_id character varying(64) NOT NULL,
  summary_model_id character varying(64) NOT NULL,
  cos_config jsonb DEFAULT '{}'::jsonb NOT NULL,
  vlm_config jsonb DEFAULT '{}'::jsonb NOT NULL,
  extract_config jsonb,
  created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
  updated_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
  deleted_at timestamp with time zone,
  is_temporary boolean DEFAULT false NOT NULL,
  type character varying(32) DEFAULT 'document'::character varying NOT NULL,
  faq_config jsonb,
  question_generation_config jsonb,
  storage_provider_config jsonb,
  is_pinned boolean DEFAULT false NOT NULL,
  pinned_at timestamp with time zone,
  asr_config jsonb,
  vector_store_id character varying(36),
  wiki_config jsonb,
  indexing_strategy jsonb,
  creator_id character varying(36),
  storage_backend_id character varying(36),
  auto_tag_config jsonb,
  profile_config jsonb,
  generated_profile jsonb,
  CONSTRAINT "knowledge_bases_pkey" PRIMARY KEY (id)
);
CREATE TABLE "knowledge_processing_spans" (
  id bigserial NOT NULL,
  knowledge_id character varying(64) NOT NULL,
  attempt integer DEFAULT 1 NOT NULL,
  span_id character varying(64) NOT NULL,
  parent_span_id character varying(64),
  name character varying(255) NOT NULL,
  kind character varying(16) NOT NULL,
  status character varying(16) NOT NULL,
  input jsonb,
  output jsonb,
  metadata jsonb,
  error_code character varying(64),
  error_message text,
  error_detail text,
  started_at timestamp with time zone,
  finished_at timestamp with time zone,
  duration_ms bigint,
  created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
  updated_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
  CONSTRAINT "knowledge_processing_spans_pkey" PRIMARY KEY (id),
  CONSTRAINT "uq_kpspan_attempt_span" UNIQUE (knowledge_id, attempt, span_id)
);
CREATE TABLE "knowledge_tag_relations" (
  knowledge_id character varying(36) NOT NULL,
  tag_id character varying(36) NOT NULL,
  created_at timestamp with time zone DEFAULT now(),
  CONSTRAINT "knowledge_tag_relations_pkey" PRIMARY KEY (knowledge_id, tag_id)
);
CREATE TABLE "knowledge_tags" (
  id character varying(36) NOT NULL,
  tenant_id integer NOT NULL,
  knowledge_base_id character varying(36) NOT NULL,
  name character varying(128) NOT NULL,
  color character varying(32),
  sort_order integer DEFAULT 0 NOT NULL,
  created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
  updated_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
  deleted_at timestamp with time zone,
  seq_id bigserial NOT NULL,
  CONSTRAINT "knowledge_tags_pkey" PRIMARY KEY (id)
);
CREATE TABLE "knowledges" (
  id character varying(36) DEFAULT uuid_generate_v4()::text NOT NULL,
  tenant_id integer NOT NULL,
  knowledge_base_id character varying(36) NOT NULL,
  type character varying(50) NOT NULL,
  title character varying(255) NOT NULL,
  description text,
  source character varying(2048) NOT NULL,
  parse_status character varying(50) DEFAULT 'unprocessed'::character varying NOT NULL,
  enable_status character varying(50) DEFAULT 'enabled'::character varying NOT NULL,
  embedding_model_id character varying(64),
  file_name character varying(255),
  file_type character varying(50),
  file_size bigint,
  file_path text,
  file_hash character varying(64),
  storage_size bigint DEFAULT 0 NOT NULL,
  metadata jsonb,
  created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
  updated_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
  processed_at timestamp with time zone,
  error_message text,
  deleted_at timestamp with time zone,
  summary_status character varying(32) DEFAULT 'none'::character varying,
  last_faq_import_result json,
  channel character varying(50) DEFAULT 'web'::character varying NOT NULL,
  pending_subtasks_count integer DEFAULT 0 NOT NULL,
  custom_metadata jsonb DEFAULT '{}'::jsonb NOT NULL,
  folder_path character varying(1024) DEFAULT ''::character varying NOT NULL,
  profile jsonb,
  CONSTRAINT "knowledges_pkey" PRIMARY KEY (id)
);
CREATE TABLE "mcp_endpoints" (
  id character varying(36) DEFAULT uuid_generate_v4()::text NOT NULL,
  tenant_id bigint NOT NULL,
  name character varying(255) DEFAULT ''::character varying NOT NULL,
  description text DEFAULT ''::text NOT NULL,
  enabled boolean DEFAULT true NOT NULL,
  token_hash character varying(64) DEFAULT ''::character varying NOT NULL,
  token_hint character varying(16) DEFAULT ''::character varying NOT NULL,
  knowledge_base_ids jsonb DEFAULT '[]'::jsonb NOT NULL,
  tools jsonb DEFAULT '[]'::jsonb NOT NULL,
  default_agent_id character varying(36) DEFAULT ''::character varying NOT NULL,
  rate_limit_per_minute integer DEFAULT 60 NOT NULL,
  last_used_at timestamp with time zone,
  created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
  updated_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
  deleted_at timestamp with time zone,
  CONSTRAINT "mcp_endpoints_pkey" PRIMARY KEY (id)
);
CREATE TABLE "mcp_metadata" (
  tenant_id bigint NOT NULL,
  service_id character varying(36) NOT NULL,
  principal character varying(255) DEFAULT ''::character varying NOT NULL,
  config_fingerprint character varying(64) NOT NULL,
  tools jsonb NOT NULL,
  instructions text DEFAULT ''::text NOT NULL,
  server_name text DEFAULT ''::text NOT NULL,
  server_version text DEFAULT ''::text NOT NULL,
  server_description text DEFAULT ''::text NOT NULL,
  synced_at timestamp with time zone NOT NULL,
  CONSTRAINT "mcp_metadata_pkey" PRIMARY KEY (tenant_id, service_id, principal)
);
CREATE TABLE "mcp_oauth_clients" (
  id character varying(36) NOT NULL,
  tenant_id integer NOT NULL,
  service_id character varying(36) NOT NULL,
  client_id character varying(512) NOT NULL,
  client_secret text,
  redirect_uri character varying(1024),
  created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
  updated_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
  CONSTRAINT "mcp_oauth_clients_pkey" PRIMARY KEY (id)
);
CREATE TABLE "mcp_oauth_tokens" (
  id character varying(36) NOT NULL,
  tenant_id integer NOT NULL,
  user_id character varying(512) NOT NULL,
  service_id character varying(36) NOT NULL,
  access_token text,
  refresh_token text,
  token_type character varying(32),
  expires_at timestamp with time zone,
  created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
  updated_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
  principal_type character varying(32) NOT NULL,
  principal_id character varying(512) NOT NULL,
  refresh_lease_id character varying(36),
  refresh_lease_until timestamp with time zone,
  CONSTRAINT "mcp_oauth_tokens_pkey" PRIMARY KEY (id)
);
CREATE TABLE "mcp_services" (
  id character varying(36) NOT NULL,
  tenant_id integer NOT NULL,
  name character varying(255) NOT NULL,
  description text,
  enabled boolean DEFAULT true,
  transport_type character varying(50) NOT NULL,
  url character varying(512),
  headers jsonb,
  auth_config jsonb,
  advanced_config jsonb,
  stdio_config jsonb,
  env_vars jsonb,
  created_at timestamp without time zone DEFAULT CURRENT_TIMESTAMP,
  updated_at timestamp without time zone DEFAULT CURRENT_TIMESTAMP,
  deleted_at timestamp without time zone,
  is_builtin boolean DEFAULT false NOT NULL,
  usage_instructions text DEFAULT ''::text NOT NULL,
  CONSTRAINT "mcp_services_pkey" PRIMARY KEY (id)
);
CREATE TABLE "mcp_tool_approvals" (
  id character varying(36) NOT NULL,
  tenant_id integer NOT NULL,
  service_id character varying(36) NOT NULL,
  tool_name character varying(512) NOT NULL,
  require_approval boolean DEFAULT false NOT NULL,
  created_at timestamp without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
  updated_at timestamp without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
  enabled boolean DEFAULT true NOT NULL,
  risk character varying(16) DEFAULT ''::character varying NOT NULL,
  observed_risk character varying(16) DEFAULT ''::character varying NOT NULL,
  CONSTRAINT "mcp_tool_approvals_pkey" PRIMARY KEY (id)
);
CREATE TABLE "memory_doc_affinity" (
  id character varying(36) DEFAULT uuid_generate_v4()::text NOT NULL,
  tenant_id integer NOT NULL,
  subject_id character varying(512) NOT NULL,
  knowledge_id character varying(36) NOT NULL,
  knowledge_base_id character varying(36) DEFAULT ''::character varying NOT NULL,
  title character varying(512) DEFAULT ''::character varying NOT NULL,
  hits integer DEFAULT 0 NOT NULL,
  last_used_at timestamp with time zone,
  created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
  updated_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "memory_doc_affinity_pkey" PRIMARY KEY (id)
);
CREATE TABLE "memory_extraction_sessions" (
  tenant_id bigint NOT NULL,
  subject_id character varying(512) NOT NULL,
  session_id character varying(36) NOT NULL,
  revision bigint DEFAULT 0 NOT NULL,
  cursor_at timestamp with time zone,
  cursor_id character varying(36) DEFAULT ''::character varying NOT NULL,
  pending boolean DEFAULT false NOT NULL,
  failure_count integer DEFAULT 0 NOT NULL,
  failure_code character varying(64) DEFAULT ''::character varying NOT NULL,
  failed_from_at timestamp with time zone,
  failed_from_id character varying(36) DEFAULT ''::character varying NOT NULL,
  failed_to_at timestamp with time zone,
  failed_to_id character varying(36) DEFAULT ''::character varying NOT NULL,
  failed_at timestamp with time zone,
  updated_at timestamp with time zone NOT NULL,
  CONSTRAINT "memory_extraction_sessions_pkey" PRIMARY KEY (tenant_id, subject_id, session_id)
);
CREATE TABLE "memory_item_embeddings" (
  item_id character varying(36) NOT NULL,
  tenant_id integer NOT NULL,
  subject_id character varying(512) NOT NULL,
  model_id character varying(64) DEFAULT ''::character varying NOT NULL,
  dims integer DEFAULT 0 NOT NULL,
  vector bytea,
  created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
  updated_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "memory_item_embeddings_pkey" PRIMARY KEY (item_id)
);
CREATE TABLE "memory_items" (
  id character varying(36) DEFAULT uuid_generate_v4()::text NOT NULL,
  tenant_id integer NOT NULL,
  subject_id character varying(512) NOT NULL,
  kind character varying(32) NOT NULL,
  content text NOT NULL,
  topic character varying(255) DEFAULT ''::character varying NOT NULL,
  normalized_key character varying(255) DEFAULT ''::character varying NOT NULL,
  importance smallint DEFAULT 3 NOT NULL,
  origin character varying(16) DEFAULT 'extracted'::character varying NOT NULL,
  status character varying(16) DEFAULT 'active'::character varying NOT NULL,
  source_session_id character varying(36),
  source_message_id character varying(36),
  valid_from timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
  invalid_at timestamp with time zone,
  expires_at timestamp with time zone,
  superseded_by character varying(36),
  last_used_at timestamp with time zone,
  use_count integer DEFAULT 0 NOT NULL,
  created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
  updated_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
  replaces_id character varying(36) DEFAULT ''::character varying NOT NULL,
  CONSTRAINT "memory_items_pkey" PRIMARY KEY (id)
);
CREATE TABLE "memory_subjects" (
  id character varying(36) DEFAULT uuid_generate_v4()::text NOT NULL,
  tenant_id integer NOT NULL,
  subject_id character varying(512) NOT NULL,
  enabled boolean DEFAULT true NOT NULL,
  block_text text DEFAULT ''::text NOT NULL,
  block_updated_at timestamp with time zone,
  item_count integer DEFAULT 0 NOT NULL,
  last_extracted_at timestamp with time zone,
  extract_cursor timestamp with time zone,
  pending_sessions jsonb,
  extract_scheduled_at timestamp with time zone,
  created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
  updated_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
  consolidated_at timestamp with time zone,
  forced_consolidated_at timestamp with time zone,
  extraction_state jsonb,
  CONSTRAINT "memory_subjects_pkey" PRIMARY KEY (id)
);
CREATE TABLE "memory_tombstones" (
  id character varying(36) DEFAULT uuid_generate_v4()::text NOT NULL,
  tenant_id integer NOT NULL,
  subject_id character varying(512) NOT NULL,
  topic character varying(255) DEFAULT ''::character varying NOT NULL,
  fingerprint character varying(64) NOT NULL,
  source_message_id character varying(36),
  created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "memory_tombstones_pkey" PRIMARY KEY (id)
);
CREATE TABLE "memory_topic_stats" (
  id character varying(36) DEFAULT uuid_generate_v4()::text NOT NULL,
  tenant_id integer NOT NULL,
  subject_id character varying(512) NOT NULL,
  normalized_key character varying(255) NOT NULL,
  topic character varying(255) DEFAULT ''::character varying NOT NULL,
  hits integer DEFAULT 0 NOT NULL,
  last_seen_at timestamp with time zone,
  promoted_at timestamp with time zone,
  created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
  updated_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
  aliases jsonb DEFAULT '[]'::jsonb NOT NULL,
  CONSTRAINT "memory_topic_stats_pkey" PRIMARY KEY (id)
);
CREATE TABLE "message_artifacts" (
  id character varying(36) DEFAULT uuid_generate_v4()::text NOT NULL,
  session_id character varying(36) NOT NULL,
  message_id character varying(36) NOT NULL,
  "position" integer NOT NULL,
  url text DEFAULT ''::text NOT NULL,
  file_name text DEFAULT ''::text NOT NULL,
  file_type character varying(32) DEFAULT ''::character varying NOT NULL,
  file_size bigint DEFAULT 0 NOT NULL,
  content_hash character varying(64) DEFAULT ''::character varying NOT NULL,
  source_path text DEFAULT ''::text NOT NULL,
  mod_time character varying(64) DEFAULT ''::character varying NOT NULL,
  created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
  deleted_at timestamp with time zone,
  CONSTRAINT "message_artifacts_pkey" PRIMARY KEY (id)
);
CREATE TABLE "message_suggestion_events" (
  id bigserial NOT NULL,
  tenant_id integer NOT NULL,
  session_id character varying(36) NOT NULL,
  suggestion_set_id character varying(36) NOT NULL,
  question_id character varying(64) DEFAULT ''::character varying NOT NULL,
  event_type character varying(32) NOT NULL,
  actor_id character varying(512) DEFAULT ''::character varying NOT NULL,
  created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
  CONSTRAINT "message_suggestion_events_pkey" PRIMARY KEY (id)
);
CREATE TABLE "message_suggestion_sets" (
  id character varying(36) DEFAULT uuid_generate_v4()::text NOT NULL,
  tenant_id integer NOT NULL,
  session_id character varying(36) NOT NULL,
  assistant_message_id character varying(36) NOT NULL,
  agent_id character varying(36) DEFAULT ''::character varying NOT NULL,
  agent_tenant_id integer DEFAULT 0 NOT NULL,
  placement character varying(32) NOT NULL,
  config_hash character varying(64) NOT NULL,
  locale character varying(16) DEFAULT ''::character varying NOT NULL,
  status character varying(16) NOT NULL,
  allow_regenerate boolean DEFAULT false NOT NULL,
  suppression_reason character varying(64) DEFAULT ''::character varying NOT NULL,
  questions jsonb DEFAULT '[]'::jsonb NOT NULL,
  model_id character varying(64) DEFAULT ''::character varying NOT NULL,
  prompt_tokens integer DEFAULT 0 NOT NULL,
  completion_tokens integer DEFAULT 0 NOT NULL,
  latency_ms bigint DEFAULT 0 NOT NULL,
  error_code character varying(64) DEFAULT ''::character varying NOT NULL,
  lease_until timestamp with time zone,
  generated_at timestamp with time zone,
  created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
  updated_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
  CONSTRAINT "message_suggestion_sets_pkey" PRIMARY KEY (id)
);
CREATE TABLE "messages" (
  id character varying(36) DEFAULT uuid_generate_v4()::text NOT NULL,
  request_id character varying(36) NOT NULL,
  session_id character varying(36) NOT NULL,
  role character varying(50) NOT NULL,
  content text NOT NULL,
  knowledge_references jsonb DEFAULT '[]'::jsonb NOT NULL,
  agent_steps jsonb,
  is_completed boolean DEFAULT false NOT NULL,
  created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
  updated_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
  deleted_at timestamp with time zone,
  mentioned_items jsonb DEFAULT '[]'::jsonb,
  is_fallback boolean DEFAULT false,
  agent_duration_ms bigint DEFAULT 0,
  knowledge_id character varying(36),
  images jsonb DEFAULT '[]'::jsonb,
  channel character varying(50) DEFAULT ''::character varying NOT NULL,
  rendered_content text DEFAULT ''::text NOT NULL,
  attachments jsonb DEFAULT '[]'::jsonb,
  agent_id character varying(36) DEFAULT ''::character varying NOT NULL,
  agent_tenant_id integer DEFAULT 0 NOT NULL,
  model_id character varying(64) DEFAULT ''::character varying NOT NULL,
  execution_context jsonb DEFAULT '{}'::jsonb NOT NULL,
  artifacts jsonb DEFAULT '[]'::jsonb,
  used_memories jsonb,
  usage jsonb,
  sandbox_checkpoint jsonb,
  context_checkpoint jsonb,
  run_state character varying(32) DEFAULT ''::character varying NOT NULL,
  CONSTRAINT "messages_pkey" PRIMARY KEY (id)
);
CREATE TABLE "model_catalog_configs" (
  id integer NOT NULL,
  version bigint DEFAULT 0 NOT NULL,
  "overlay" jsonb NOT NULL,
  history jsonb NOT NULL,
  updated_by character varying(36) DEFAULT ''::character varying NOT NULL,
  updated_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
  CONSTRAINT "model_catalog_configs_id_check" CHECK ((id = 1)),
  CONSTRAINT "model_catalog_configs_pkey" PRIMARY KEY (id)
);
CREATE TABLE "model_circuits" (
  tenant_id bigint NOT NULL,
  model_id text NOT NULL,
  failures integer NOT NULL,
  until_ms bigint NOT NULL,
  CONSTRAINT "model_circuits_pkey" PRIMARY KEY (tenant_id, model_id)
);
CREATE TABLE "model_governance" (
  tenant_id bigint NOT NULL,
  revision bigint DEFAULT 0 NOT NULL,
  document text DEFAULT '{}'::text NOT NULL,
  CONSTRAINT "model_governance_pkey" PRIMARY KEY (tenant_id)
);
CREATE TABLE "model_usage_days" (
  tenant_id bigint NOT NULL,
  scope text NOT NULL,
  target text NOT NULL,
  day text NOT NULL,
  currency text NOT NULL,
  calls bigint NOT NULL,
  tokens bigint NOT NULL,
  micros bigint NOT NULL,
  CONSTRAINT "model_usage_days_pkey" PRIMARY KEY (tenant_id, scope, target, day, currency)
);
CREATE TABLE "model_usage_events" (
  id text NOT NULL,
  tenant_id bigint NOT NULL,
  call_id text NOT NULL,
  started_ms bigint NOT NULL,
  day text NOT NULL,
  duration_ms bigint NOT NULL,
  model_id text NOT NULL,
  primary_id text NOT NULL,
  model_name text NOT NULL,
  provider text NOT NULL,
  kind text NOT NULL,
  attempt integer NOT NULL,
  trigger_reason text NOT NULL,
  status text NOT NULL,
  reason text NOT NULL,
  source text NOT NULL,
  purpose text NOT NULL,
  principal text NOT NULL,
  api_key_id text NOT NULL,
  channel_id text NOT NULL,
  agent_id text NOT NULL,
  session_id text NOT NULL,
  kb_id text NOT NULL,
  document_id text NOT NULL,
  data_source_id text NOT NULL,
  task_id text NOT NULL,
  automation_id text NOT NULL,
  quality text NOT NULL,
  input_tokens bigint NOT NULL,
  output_tokens bigint NOT NULL,
  total_tokens bigint NOT NULL,
  cache_read bigint NOT NULL,
  cache_write bigint NOT NULL,
  audio_ms bigint NOT NULL,
  cost_micros bigint NOT NULL,
  currency text NOT NULL,
  price text NOT NULL,
  reserved_tokens bigint NOT NULL,
  reserved_micros bigint NOT NULL,
  CONSTRAINT "model_usage_events_pkey" PRIMARY KEY (id)
);
CREATE TABLE "models" (
  id character varying(64) DEFAULT uuid_generate_v4()::text NOT NULL,
  tenant_id integer NOT NULL,
  name character varying(255) NOT NULL,
  display_name character varying(255) DEFAULT ''::character varying NOT NULL,
  type character varying(50) NOT NULL,
  source character varying(50) NOT NULL,
  description text,
  parameters jsonb NOT NULL,
  is_default boolean DEFAULT false NOT NULL,
  status character varying(50) DEFAULT 'active'::character varying NOT NULL,
  created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
  updated_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
  deleted_at timestamp with time zone,
  is_builtin boolean DEFAULT false NOT NULL,
  managed_by character varying(32) DEFAULT ''::character varying NOT NULL,
  CONSTRAINT "models_pkey" PRIMARY KEY (id)
);
CREATE TABLE "notifications" (
  id character varying(36) NOT NULL,
  tenant_id bigint NOT NULL,
  user_id character varying(36) NOT NULL,
  kind character varying(64) NOT NULL,
  title character varying(255) NOT NULL,
  body text DEFAULT ''::text NOT NULL,
  link text DEFAULT ''::text NOT NULL,
  source_type character varying(32) DEFAULT ''::character varying NOT NULL,
  source_id character varying(36) DEFAULT ''::character varying NOT NULL,
  read_at timestamp with time zone,
  created_at timestamp with time zone NOT NULL,
  CONSTRAINT "notifications_pkey" PRIMARY KEY (id)
);
CREATE TABLE "organization_join_requests" (
  id character varying(36) DEFAULT uuid_generate_v4()::text NOT NULL,
  organization_id character varying(36) NOT NULL,
  user_id character varying(36) NOT NULL,
  tenant_id integer NOT NULL,
  status character varying(32) DEFAULT 'pending'::character varying NOT NULL,
  requested_role character varying(32) DEFAULT 'viewer'::character varying NOT NULL,
  request_type character varying(32) DEFAULT 'join'::character varying NOT NULL,
  prev_role character varying(32),
  message text,
  reviewed_by character varying(36),
  reviewed_at timestamp with time zone,
  review_message text,
  created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
  updated_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "organization_join_requests_pkey" PRIMARY KEY (id)
);
CREATE TABLE "organization_members_pre_plan3" (
  id character varying(36) DEFAULT uuid_generate_v4()::text NOT NULL,
  organization_id character varying(36) NOT NULL,
  user_id character varying(36) NOT NULL,
  tenant_id integer NOT NULL,
  role character varying(32) DEFAULT 'viewer'::character varying NOT NULL,
  created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
  updated_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "organization_members_pkey" PRIMARY KEY (id)
);
CREATE TABLE "organization_tenant_members" (
  id character varying(36) DEFAULT uuid_generate_v4()::text NOT NULL,
  organization_id character varying(36) NOT NULL,
  tenant_id integer NOT NULL,
  role character varying(32) DEFAULT 'viewer'::character varying NOT NULL,
  representative_user_id character varying(36) DEFAULT ''::character varying NOT NULL,
  joined_at timestamp with time zone,
  created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
  updated_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
  CONSTRAINT "organization_tenant_members_pkey" PRIMARY KEY (id)
);
CREATE TABLE "organizations" (
  id character varying(36) DEFAULT uuid_generate_v4()::text NOT NULL,
  name character varying(255) NOT NULL,
  description text,
  owner_id character varying(36) NOT NULL,
  invite_code character varying(32),
  require_approval boolean DEFAULT false,
  invite_code_expires_at timestamp with time zone,
  invite_code_validity_days smallint DEFAULT 7 NOT NULL,
  avatar character varying(512) DEFAULT ''::character varying,
  searchable boolean DEFAULT false NOT NULL,
  member_limit integer DEFAULT 50 NOT NULL,
  created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
  updated_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
  deleted_at timestamp with time zone,
  owner_tenant_id bigint NOT NULL,
  CONSTRAINT "organizations_pkey" PRIMARY KEY (id)
);
CREATE TABLE "resource_access_grants" (
  id character varying(36) NOT NULL,
  token_hash character varying(64) NOT NULL,
  resource_id character varying(36) NOT NULL,
  access_scope character varying(16) DEFAULT 'read'::character varying NOT NULL,
  expires_at timestamp with time zone NOT NULL,
  revoked_at timestamp with time zone,
  created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "resource_access_grants_pkey" PRIMARY KEY (id),
  CONSTRAINT "resource_access_grants_token_hash_key" UNIQUE (token_hash)
);
CREATE TABLE "resource_bindings" (
  id character varying(36) NOT NULL,
  resource_id character varying(36) NOT NULL,
  tenant_id bigint NOT NULL,
  owner_type character varying(32) NOT NULL,
  owner_id character varying(64) NOT NULL,
  relation character varying(32) DEFAULT 'attachment'::character varying NOT NULL,
  created_at timestamp without time zone DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "resource_bindings_pkey" PRIMARY KEY (id)
);
CREATE TABLE "resources" (
  id character varying(36) NOT NULL,
  handle character varying(22) NOT NULL,
  tenant_id bigint NOT NULL,
  storage_backend_id character varying(36),
  provider character varying(32) NOT NULL,
  physical_path text NOT NULL,
  location_hash character varying(64) NOT NULL,
  kind character varying(32) DEFAULT 'file'::character varying NOT NULL,
  mime_type character varying(255) DEFAULT ''::character varying NOT NULL,
  original_name character varying(1024) DEFAULT ''::character varying NOT NULL,
  size bigint DEFAULT 0 NOT NULL,
  content_hash character varying(64) DEFAULT ''::character varying NOT NULL,
  lifecycle character varying(16) DEFAULT 'persistent'::character varying NOT NULL,
  expires_at timestamp without time zone,
  state character varying(16) DEFAULT 'active'::character varying NOT NULL,
  created_at timestamp without time zone DEFAULT CURRENT_TIMESTAMP,
  updated_at timestamp without time zone DEFAULT CURRENT_TIMESTAMP,
  deleted_at timestamp without time zone,
  CONSTRAINT "resources_pkey" PRIMARY KEY (id),
  CONSTRAINT "resources_handle_key" UNIQUE (handle)
);
CREATE TABLE "sandbox_user_machines" (
  machine_digest character varying(64) NOT NULL,
  owner_tenant_id bigint NOT NULL,
  owner_id character varying(512) NOT NULL,
  config_tenant_id bigint NOT NULL,
  config_id character varying(64) NOT NULL,
  empty_since timestamp with time zone,
  CONSTRAINT "sandbox_user_machines_pkey" PRIMARY KEY (machine_digest)
);
CREATE TABLE "session_sandbox_assignments" (
  session_id character varying(36) NOT NULL,
  config_tenant_id bigint DEFAULT 0 NOT NULL,
  config_id character varying(64) DEFAULT ''::character varying NOT NULL,
  machine_digest character varying(64) DEFAULT ''::character varying NOT NULL,
  released_at timestamp with time zone,
  cleanup_due_at timestamp with time zone,
  CONSTRAINT "session_sandbox_assignments_pkey" PRIMARY KEY (session_id)
);
CREATE TABLE "session_secrets" (
  tenant_id bigint NOT NULL,
  session_id character varying(36) NOT NULL,
  name character varying(64) NOT NULL,
  secret_encrypted text NOT NULL,
  expires_at timestamp with time zone,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  updated_at timestamp with time zone DEFAULT now() NOT NULL,
  CONSTRAINT "session_secrets_pkey" PRIMARY KEY (session_id, name)
);
CREATE TABLE "sessions" (
  id character varying(36) DEFAULT uuid_generate_v4()::text NOT NULL,
  tenant_id integer NOT NULL,
  title character varying(255),
  description text,
  knowledge_base_id character varying(36),
  max_rounds integer DEFAULT 5 NOT NULL,
  enable_rewrite boolean DEFAULT true NOT NULL,
  fallback_strategy character varying(255) DEFAULT 'fixed'::character varying NOT NULL,
  fallback_response text DEFAULT '很抱歉，我暂时无法回答这个问题。'::text NOT NULL,
  keyword_threshold double precision DEFAULT 0.5 NOT NULL,
  vector_threshold double precision DEFAULT 0.5 NOT NULL,
  rerank_model_id character varying(64),
  embedding_top_k integer DEFAULT 10 NOT NULL,
  rerank_top_k integer DEFAULT 10 NOT NULL,
  rerank_threshold double precision DEFAULT 0.65 NOT NULL,
  summary_model_id character varying(64),
  summary_parameters jsonb DEFAULT '{}'::jsonb NOT NULL,
  agent_config jsonb,
  context_config jsonb,
  created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
  updated_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
  deleted_at timestamp with time zone,
  agent_id character varying(36),
  user_id character varying(512),
  is_pinned boolean DEFAULT false NOT NULL,
  pinned_at timestamp with time zone,
  sandbox_config_id character varying(36) DEFAULT NULL::character varying,
  parent_session_id character varying(36),
  forked_from_message_id character varying(36),
  fork_bootstrap jsonb,
  sandbox_config_tenant_id bigint DEFAULT 0 NOT NULL,
  host_workspace_dir character varying(1024) DEFAULT NULL::character varying,
  kind character varying(32) DEFAULT ''::character varying NOT NULL,
  owner_auth_source character varying(32) DEFAULT ''::character varying NOT NULL,
  CONSTRAINT "sessions_pkey" PRIMARY KEY (id)
);
CREATE TABLE "storage_backends" (
  id character varying(36) NOT NULL,
  tenant_id bigint NOT NULL,
  name character varying(255) NOT NULL,
  provider character varying(32) NOT NULL,
  config jsonb DEFAULT '{}'::jsonb NOT NULL,
  source character varying(16) DEFAULT 'user'::character varying NOT NULL,
  status character varying(16) DEFAULT 'active'::character varying NOT NULL,
  legacy_alias boolean DEFAULT false NOT NULL,
  created_at timestamp without time zone DEFAULT CURRENT_TIMESTAMP,
  updated_at timestamp without time zone DEFAULT CURRENT_TIMESTAMP,
  deleted_at timestamp without time zone,
  CONSTRAINT "storage_backends_pkey" PRIMARY KEY (id)
);
CREATE TABLE "sync_logs" (
  id character varying(36) NOT NULL,
  data_source_id character varying(36) NOT NULL,
  tenant_id bigint NOT NULL,
  status character varying(32) NOT NULL,
  started_at timestamp without time zone DEFAULT CURRENT_TIMESTAMP,
  finished_at timestamp without time zone,
  items_total integer DEFAULT 0,
  items_created integer DEFAULT 0,
  items_updated integer DEFAULT 0,
  items_deleted integer DEFAULT 0,
  items_skipped integer DEFAULT 0,
  items_failed integer DEFAULT 0,
  error_message text,
  result jsonb,
  created_at timestamp without time zone DEFAULT CURRENT_TIMESTAMP,
  updated_at timestamp without time zone DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "sync_logs_pkey" PRIMARY KEY (id)
);
CREATE TABLE "system_settings" (
  id bigserial NOT NULL,
  key character varying(128) NOT NULL,
  value jsonb NOT NULL,
  value_type character varying(16) NOT NULL,
  category character varying(32) NOT NULL,
  description text DEFAULT ''::text NOT NULL,
  is_secret boolean DEFAULT false NOT NULL,
  requires_restart boolean DEFAULT false NOT NULL,
  last_modified_by character varying(36) DEFAULT ''::character varying NOT NULL,
  created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
  updated_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
  CONSTRAINT "system_settings_pkey" PRIMARY KEY (id),
  CONSTRAINT "system_settings_key_key" UNIQUE (key)
);
CREATE TABLE "task_dead_letters" (
  id bigserial NOT NULL,
  tenant_id bigint NOT NULL,
  task_type character varying(64) NOT NULL,
  scope character varying(32) NOT NULL,
  scope_id character varying(64) NOT NULL,
  related_id character varying(64) DEFAULT ''::character varying NOT NULL,
  payload jsonb NOT NULL,
  last_error text DEFAULT ''::text NOT NULL,
  fail_count integer NOT NULL,
  failed_at timestamp with time zone DEFAULT now() NOT NULL,
  CONSTRAINT "task_dead_letters_pkey" PRIMARY KEY (id)
);
CREATE TABLE "task_pending_ops" (
  id bigserial NOT NULL,
  tenant_id bigint NOT NULL,
  task_type character varying(64) NOT NULL,
  scope character varying(32) NOT NULL,
  scope_id character varying(64) NOT NULL,
  op character varying(32) NOT NULL,
  dedup_key text DEFAULT ''::character varying NOT NULL,
  payload jsonb DEFAULT '{}'::jsonb NOT NULL,
  fail_count integer DEFAULT 0 NOT NULL,
  enqueued_at timestamp with time zone DEFAULT now() NOT NULL,
  claimed_at timestamp with time zone,
  claim_epoch bigint DEFAULT 0 NOT NULL,
  CONSTRAINT "task_pending_ops_pkey" PRIMARY KEY (id)
);
CREATE TABLE "temporary_documents" (
  id character varying(36) NOT NULL,
  tenant_id bigint NOT NULL,
  session_id character varying(36) NOT NULL,
  resource_ref text NOT NULL,
  file_name character varying(1024) NOT NULL,
  file_type character varying(32) NOT NULL,
  mime_type character varying(255) DEFAULT ''::character varying NOT NULL,
  file_size bigint NOT NULL,
  status character varying(16) DEFAULT 'uploaded'::character varying NOT NULL,
  content text DEFAULT ''::text NOT NULL,
  chunks jsonb DEFAULT '[]'::jsonb NOT NULL,
  image_refs jsonb DEFAULT '[]'::jsonb NOT NULL,
  metadata jsonb DEFAULT '{}'::jsonb NOT NULL,
  processing_options jsonb DEFAULT '{}'::jsonb NOT NULL,
  token_count integer DEFAULT 0 NOT NULL,
  chunk_count integer DEFAULT 0 NOT NULL,
  error_message text DEFAULT ''::text NOT NULL,
  expires_at timestamp without time zone NOT NULL,
  started_at timestamp without time zone,
  ready_at timestamp without time zone,
  created_at timestamp without time zone DEFAULT CURRENT_TIMESTAMP,
  updated_at timestamp without time zone DEFAULT CURRENT_TIMESTAMP,
  deleted_at timestamp without time zone,
  CONSTRAINT "temporary_documents_pkey" PRIMARY KEY (id)
);
CREATE TABLE "tenant_api_keys" (
  id bigserial NOT NULL,
  tenant_id integer,
  name character varying(128) NOT NULL,
  key_hash character varying(64) NOT NULL,
  api_key text DEFAULT ''::text NOT NULL,
  full_access boolean DEFAULT false NOT NULL,
  knowledge_base_ids jsonb DEFAULT '[]'::jsonb NOT NULL,
  capabilities jsonb DEFAULT '[]'::jsonb NOT NULL,
  last_used_at timestamp with time zone,
  expires_at timestamp with time zone,
  revoked_at timestamp with time zone,
  created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
  updated_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
  scope_type character varying(16) DEFAULT 'tenant'::character varying NOT NULL,
  CONSTRAINT "tenant_api_keys_pkey" PRIMARY KEY (id),
  CONSTRAINT "tenant_api_keys_key_hash_key" UNIQUE (key_hash),
  CONSTRAINT "chk_tenant_api_keys_scope" CHECK (((((scope_type)::text = 'tenant'::text) AND (tenant_id IS NOT NULL)) OR (((scope_type)::text = 'platform'::text) AND (tenant_id IS NULL) AND (full_access = false))))
);
CREATE TABLE "tenant_disabled_shared_agents" (
  tenant_id bigint NOT NULL,
  agent_id character varying(36) NOT NULL,
  source_tenant_id bigint NOT NULL,
  created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "tenant_disabled_shared_agents_pkey" PRIMARY KEY (tenant_id, agent_id, source_tenant_id)
);
CREATE TABLE "tenant_invitations" (
  id bigserial NOT NULL,
  tenant_id integer NOT NULL,
  invitee_user_id character varying(36) DEFAULT ''::character varying NOT NULL,
  invited_by character varying(36),
  role character varying(20) NOT NULL,
  status character varying(20) DEFAULT 'pending'::character varying NOT NULL,
  message character varying(500),
  expires_at timestamp with time zone NOT NULL,
  responded_at timestamp with time zone,
  created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
  updated_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
  deleted_at timestamp with time zone,
  token character varying(64) DEFAULT ''::character varying NOT NULL,
  accepted_count integer DEFAULT 0 NOT NULL,
  CONSTRAINT "tenant_invitations_pkey" PRIMARY KEY (id)
);
CREATE TABLE "tenant_members" (
  id bigserial NOT NULL,
  user_id character varying(36) NOT NULL,
  tenant_id integer NOT NULL,
  role character varying(20) DEFAULT 'contributor'::character varying NOT NULL,
  status character varying(20) DEFAULT 'active'::character varying NOT NULL,
  invited_by character varying(36),
  joined_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
  created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
  updated_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
  deleted_at timestamp with time zone,
  CONSTRAINT "tenant_members_pkey" PRIMARY KEY (id)
);
CREATE TABLE "tenant_sandbox_configs" (
  id character varying(36) NOT NULL,
  tenant_id bigint NOT NULL,
  name character varying(255) NOT NULL,
  description text,
  sandbox_type character varying(32) NOT NULL,
  config jsonb NOT NULL,
  cordoned_at timestamp with time zone,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  updated_at timestamp with time zone DEFAULT now() NOT NULL,
  deleted_at timestamp with time zone,
  CONSTRAINT "tenant_sandbox_configs_pkey" PRIMARY KEY (id)
);
CREATE TABLE "tenant_skill_catalog" (
  id character varying(36) NOT NULL,
  tenant_id bigint NOT NULL,
  name character varying(255) NOT NULL,
  version character varying(64),
  description text,
  instructions text,
  bundle_ref character varying(1024),
  bundle_sha256 character varying(64),
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  updated_at timestamp with time zone DEFAULT now() NOT NULL,
  deleted_at timestamp with time zone,
  CONSTRAINT "tenant_skill_catalog_pkey" PRIMARY KEY (id)
);
CREATE TABLE "tenant_skill_snapshots" (
  id character varying(36) NOT NULL,
  tenant_id bigint NOT NULL,
  sandbox_config_id character varying(36) NOT NULL,
  skill_id character varying(36),
  snapshot_id character varying(255),
  parent_snapshot_id character varying(255),
  generation integer DEFAULT 0 NOT NULL,
  trigger character varying(16) NOT NULL,
  state character varying(16) NOT NULL,
  superseded_at timestamp with time zone,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  updated_at timestamp with time zone DEFAULT now() NOT NULL,
  planned_name character varying(255),
  CONSTRAINT "tenant_skill_snapshots_pkey" PRIMARY KEY (id)
);
CREATE TABLE "tenant_skills" (
  id character varying(36) NOT NULL,
  tenant_id bigint NOT NULL,
  sandbox_config_id character varying(36) NOT NULL,
  name character varying(255) NOT NULL,
  version character varying(64),
  description text,
  instructions text,
  bundle_ref character varying(1024),
  bundle_sha256 character varying(64),
  enabled boolean DEFAULT true NOT NULL,
  installed_snapshot_id character varying(255),
  status character varying(32) NOT NULL,
  error text,
  installing_since timestamp with time zone,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  updated_at timestamp with time zone DEFAULT now() NOT NULL,
  deleted_at timestamp with time zone,
  install_session_id character varying(36),
  install_message_id character varying(36),
  envs jsonb,
  catalog_id character varying(36),
  served jsonb,
  CONSTRAINT "tenant_skills_pkey" PRIMARY KEY (id)
);
CREATE TABLE "tenant_user_env_vars" (
  id character varying(36) NOT NULL,
  tenant_id bigint NOT NULL,
  principal_type character varying(32) NOT NULL,
  principal_id character varying(512) NOT NULL,
  sandbox_config_id character varying(36) NOT NULL,
  skill_id character varying(36) DEFAULT ''::character varying NOT NULL,
  name character varying(255) NOT NULL,
  value text,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  updated_at timestamp with time zone DEFAULT now() NOT NULL,
  CONSTRAINT "tenant_user_env_vars_pkey" PRIMARY KEY (id)
);
CREATE TABLE "tenants" (
  id serial NOT NULL,
  name character varying(255) NOT NULL,
  description text,
  retriever_engines jsonb DEFAULT '[]'::jsonb NOT NULL,
  status character varying(50) DEFAULT 'active'::character varying,
  business character varying(255) NOT NULL,
  storage_quota bigint DEFAULT '10737418240'::bigint NOT NULL,
  storage_used bigint DEFAULT 0 NOT NULL,
  agent_config jsonb,
  created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
  updated_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
  deleted_at timestamp with time zone,
  context_config jsonb,
  conversation_config jsonb,
  web_search_config jsonb,
  parser_engine_config jsonb,
  storage_engine_config jsonb,
  chat_history_config jsonb,
  retrieval_config jsonb,
  credentials jsonb,
  api_principal_config jsonb,
  default_storage_backend_id character varying(36),
  memory_config jsonb,
  assistant_config jsonb,
  default_settings jsonb,
  CONSTRAINT "tenants_pkey" PRIMARY KEY (id)
);
CREATE TABLE "user_kb_pins" (
  tenant_id bigint NOT NULL,
  user_id character varying(36) NOT NULL,
  kb_id character varying(36) NOT NULL,
  pinned_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
  CONSTRAINT "user_kb_pins_pkey" PRIMARY KEY (tenant_id, user_id, kb_id)
);
CREATE TABLE "user_resource_favorites" (
  user_id character varying(36) NOT NULL,
  tenant_id bigint NOT NULL,
  resource_type character varying(16) NOT NULL,
  resource_id character varying(64) NOT NULL,
  created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
  CONSTRAINT "user_resource_favorites_pkey" PRIMARY KEY (user_id, tenant_id, resource_type, resource_id)
);
CREATE TABLE "users" (
  id character varying(36) DEFAULT uuid_generate_v4()::text NOT NULL,
  username character varying(100) NOT NULL,
  email character varying(255) NOT NULL,
  password_hash character varying(255) NOT NULL,
  avatar character varying(500),
  tenant_id integer,
  is_active boolean DEFAULT true NOT NULL,
  created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
  updated_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
  deleted_at timestamp with time zone,
  can_access_all_tenants boolean DEFAULT false NOT NULL,
  preferences jsonb DEFAULT '{}'::jsonb NOT NULL,
  is_system_admin boolean DEFAULT false NOT NULL,
  CONSTRAINT "users_pkey" PRIMARY KEY (id),
  CONSTRAINT "users_username_key" UNIQUE (username),
  CONSTRAINT "users_email_key" UNIQUE (email)
);
CREATE TABLE "vector_stores" (
  id character varying(36) NOT NULL,
  name character varying(255) NOT NULL,
  engine_type character varying(50) NOT NULL,
  connection_config jsonb DEFAULT '{}'::jsonb NOT NULL,
  index_config jsonb DEFAULT '{}'::jsonb NOT NULL,
  tenant_id bigint NOT NULL,
  created_at timestamp without time zone DEFAULT CURRENT_TIMESTAMP,
  updated_at timestamp without time zone DEFAULT CURRENT_TIMESTAMP,
  deleted_at timestamp without time zone,
  CONSTRAINT "vector_stores_pkey" PRIMARY KEY (id)
);
CREATE TABLE "web_search_providers" (
  id character varying(36) NOT NULL,
  tenant_id bigint NOT NULL,
  name character varying(255) NOT NULL,
  provider character varying(50) NOT NULL,
  description text,
  parameters jsonb,
  is_default boolean DEFAULT false,
  created_at timestamp without time zone DEFAULT CURRENT_TIMESTAMP,
  updated_at timestamp without time zone DEFAULT CURRENT_TIMESTAMP,
  deleted_at timestamp without time zone,
  CONSTRAINT "web_search_providers_pkey" PRIMARY KEY (id)
);
CREATE TABLE "wiki_folders" (
  id character varying(36) NOT NULL,
  tenant_id bigint DEFAULT 0 NOT NULL,
  knowledge_base_id character varying(36) NOT NULL,
  parent_id character varying(36) DEFAULT ''::character varying NOT NULL,
  name character varying(255) NOT NULL,
  path character varying(1024) DEFAULT ''::character varying NOT NULL,
  depth integer DEFAULT 0 NOT NULL,
  sort_order integer DEFAULT 0 NOT NULL,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  updated_at timestamp with time zone DEFAULT now() NOT NULL,
  deleted_at timestamp with time zone,
  CONSTRAINT "wiki_folders_pkey" PRIMARY KEY (id)
);
CREATE TABLE "wiki_ingest_map_steps" (
  pending_op_id bigint NOT NULL,
  source_attempt integer NOT NULL,
  request_hash character varying(64) NOT NULL,
  payload bytea NOT NULL,
  CONSTRAINT "wiki_ingest_map_steps_pkey" PRIMARY KEY (pending_op_id, source_attempt, request_hash)
);
CREATE TABLE "wiki_ingest_page_progress" (
  pending_op_id bigint NOT NULL,
  slug character varying(255) NOT NULL,
  applied boolean DEFAULT false NOT NULL,
  effects_done boolean DEFAULT false NOT NULL,
  page_id character varying(64) DEFAULT ''::character varying NOT NULL,
  page_version integer DEFAULT 0 NOT NULL,
  changed boolean DEFAULT false NOT NULL,
  old_out_links jsonb DEFAULT '[]'::jsonb NOT NULL,
  new_out_links jsonb DEFAULT '[]'::jsonb NOT NULL,
  updated_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
  attempts integer DEFAULT 0 NOT NULL,
  correction boolean DEFAULT false NOT NULL,
  handed_off boolean DEFAULT false NOT NULL,
  CONSTRAINT "wiki_ingest_page_progress_check" CHECK (((NOT effects_done) OR applied)),
  CONSTRAINT "wiki_ingest_page_progress_pkey" PRIMARY KEY (pending_op_id, slug)
);
CREATE TABLE "wiki_ingest_plans" (
  pending_op_id bigint NOT NULL,
  tenant_id bigint NOT NULL,
  knowledge_base_id character varying(64) NOT NULL,
  knowledge_id character varying(128) NOT NULL,
  op character varying(32) NOT NULL,
  attempt integer DEFAULT 0 NOT NULL,
  source_attempt integer DEFAULT 0 NOT NULL,
  payload jsonb NOT NULL,
  created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
  lock_waits integer DEFAULT 0 NOT NULL,
  CONSTRAINT "wiki_ingest_plans_pkey" PRIMARY KEY (pending_op_id)
);
CREATE TABLE "wiki_ingest_results" (
  knowledge_id character varying(128) NOT NULL,
  tenant_id bigint NOT NULL,
  knowledge_base_id character varying(64) NOT NULL,
  source_attempt integer NOT NULL,
  pending_op_id bigint NOT NULL,
  status text NOT NULL,
  attempts integer DEFAULT 0 NOT NULL,
  model_calls bigint DEFAULT 0 NOT NULL,
  reported_calls bigint DEFAULT 0 NOT NULL,
  tokens bigint DEFAULT 0 NOT NULL,
  page_retries integer DEFAULT 0 NOT NULL,
  pages_done integer DEFAULT 0 NOT NULL,
  pages_total integer DEFAULT 0 NOT NULL,
  last_error text DEFAULT ''::text NOT NULL,
  dead_letter_id bigint,
  checkpoint jsonb,
  updated_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
  CONSTRAINT "wiki_ingest_results_pkey" PRIMARY KEY (knowledge_id)
);
CREATE TABLE "wiki_page_contributions" (
  page_id character varying(36) NOT NULL,
  knowledge_id character varying(128) NOT NULL,
  content text NOT NULL,
  chunk_refs jsonb NOT NULL,
  CONSTRAINT "wiki_page_contributions_pkey" PRIMARY KEY (page_id, knowledge_id)
);
CREATE TABLE "wiki_page_issues" (
  id character varying(36) NOT NULL,
  tenant_id bigint NOT NULL,
  knowledge_base_id character varying(36) NOT NULL,
  slug character varying(255) NOT NULL,
  issue_type character varying(50) NOT NULL,
  description text NOT NULL,
  suspected_knowledge_ids jsonb,
  status character varying(20) DEFAULT 'pending'::character varying NOT NULL,
  reported_by character varying(100) NOT NULL,
  created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
  updated_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
  deleted_at timestamp with time zone,
  CONSTRAINT "wiki_page_issues_pkey" PRIMARY KEY (id)
);
CREATE TABLE "wiki_page_revisions" (
  id character varying(36) NOT NULL,
  tenant_id bigint NOT NULL,
  knowledge_base_id character varying(36) NOT NULL,
  page_id character varying(36) NOT NULL,
  slug character varying(255) NOT NULL,
  version integer NOT NULL,
  title character varying(512) DEFAULT ''::character varying NOT NULL,
  page_type character varying(32) DEFAULT 'summary'::character varying NOT NULL,
  status character varying(32) DEFAULT 'published'::character varying NOT NULL,
  content text DEFAULT ''::text NOT NULL,
  summary text DEFAULT ''::text NOT NULL,
  aliases jsonb DEFAULT '[]'::jsonb,
  edit_source character varying(16) DEFAULT ''::character varying NOT NULL,
  editor_id character varying(64) DEFAULT ''::character varying NOT NULL,
  edited_at timestamp with time zone DEFAULT now() NOT NULL,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  CONSTRAINT "wiki_page_revisions_pkey" PRIMARY KEY (id)
);
CREATE TABLE "wiki_pages" (
  id character varying(36) NOT NULL,
  tenant_id bigint NOT NULL,
  knowledge_base_id character varying(36) NOT NULL,
  slug character varying(255) NOT NULL,
  title character varying(512) DEFAULT ''::character varying NOT NULL,
  page_type character varying(32) DEFAULT 'summary'::character varying NOT NULL,
  status character varying(32) DEFAULT 'published'::character varying NOT NULL,
  content text DEFAULT ''::text NOT NULL,
  summary text DEFAULT ''::text NOT NULL,
  parent_slug character varying(255) DEFAULT ''::character varying NOT NULL,
  folder_id character varying(36) DEFAULT ''::character varying NOT NULL,
  category_path jsonb DEFAULT '[]'::jsonb,
  wiki_path character varying(1024) DEFAULT ''::character varying NOT NULL,
  depth integer DEFAULT 0 NOT NULL,
  sort_order integer DEFAULT 0 NOT NULL,
  source_refs jsonb DEFAULT '[]'::jsonb,
  chunk_refs jsonb DEFAULT '[]'::jsonb,
  in_links jsonb DEFAULT '[]'::jsonb,
  out_links jsonb DEFAULT '[]'::jsonb,
  page_metadata jsonb DEFAULT '{}'::jsonb,
  aliases jsonb DEFAULT '[]'::jsonb,
  version integer DEFAULT 1 NOT NULL,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  updated_at timestamp with time zone DEFAULT now() NOT NULL,
  deleted_at timestamp with time zone,
  last_edit_source character varying(16) DEFAULT ''::character varying NOT NULL,
  last_editor_id character varying(64) DEFAULT ''::character varying NOT NULL,
  contribution_version bigint DEFAULT 0 NOT NULL,
  CONSTRAINT "wiki_pages_pkey" PRIMARY KEY (id)
);
ALTER TABLE "agent_shares" ADD CONSTRAINT "agent_shares_organization_id_fkey" FOREIGN KEY (organization_id) REFERENCES organizations(id) ON DELETE CASCADE;
ALTER TABLE "agent_shares" ADD CONSTRAINT "agent_shares_agent_id_source_tenant_id_fkey" FOREIGN KEY (agent_id, source_tenant_id) REFERENCES custom_agents(id, tenant_id) ON DELETE CASCADE;
ALTER TABLE "auth_tokens" ADD CONSTRAINT "fk_auth_tokens_user" FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE;
ALTER TABLE "im_channel_sessions" ADD CONSTRAINT "im_channel_sessions_session_id_fkey" FOREIGN KEY (session_id) REFERENCES sessions(id) ON DELETE CASCADE;
ALTER TABLE "kb_shares" ADD CONSTRAINT "kb_shares_knowledge_base_id_fkey" FOREIGN KEY (knowledge_base_id) REFERENCES knowledge_bases(id) ON DELETE CASCADE;
ALTER TABLE "kb_shares" ADD CONSTRAINT "kb_shares_organization_id_fkey" FOREIGN KEY (organization_id) REFERENCES organizations(id) ON DELETE CASCADE;
ALTER TABLE "mcp_metadata" ADD CONSTRAINT "mcp_metadata_service_id_fkey" FOREIGN KEY (service_id) REFERENCES mcp_services(id) ON DELETE CASCADE;
ALTER TABLE "mcp_oauth_clients" ADD CONSTRAINT "mcp_oauth_clients_service_id_fkey" FOREIGN KEY (service_id) REFERENCES mcp_services(id) ON DELETE CASCADE;
ALTER TABLE "mcp_oauth_tokens" ADD CONSTRAINT "mcp_oauth_tokens_service_id_fkey" FOREIGN KEY (service_id) REFERENCES mcp_services(id) ON DELETE CASCADE;
ALTER TABLE "mcp_tool_approvals" ADD CONSTRAINT "mcp_tool_approvals_service_id_fkey" FOREIGN KEY (service_id) REFERENCES mcp_services(id) ON DELETE CASCADE;
ALTER TABLE "message_suggestion_events" ADD CONSTRAINT "message_suggestion_events_tenant_id_fkey" FOREIGN KEY (tenant_id) REFERENCES tenants(id) ON DELETE CASCADE;
ALTER TABLE "message_suggestion_events" ADD CONSTRAINT "message_suggestion_events_suggestion_set_id_fkey" FOREIGN KEY (suggestion_set_id) REFERENCES message_suggestion_sets(id) ON DELETE CASCADE;
ALTER TABLE "message_suggestion_sets" ADD CONSTRAINT "message_suggestion_sets_tenant_id_fkey" FOREIGN KEY (tenant_id) REFERENCES tenants(id) ON DELETE CASCADE;
ALTER TABLE "organization_join_requests" ADD CONSTRAINT "organization_join_requests_organization_id_fkey" FOREIGN KEY (organization_id) REFERENCES organizations(id) ON DELETE CASCADE;
ALTER TABLE "organization_members_pre_plan3" ADD CONSTRAINT "organization_members_organization_id_fkey" FOREIGN KEY (organization_id) REFERENCES organizations(id) ON DELETE CASCADE;
ALTER TABLE "organization_tenant_members" ADD CONSTRAINT "organization_tenant_members_organization_id_fkey" FOREIGN KEY (organization_id) REFERENCES organizations(id) ON DELETE CASCADE;
ALTER TABLE "resource_access_grants" ADD CONSTRAINT "resource_access_grants_resource_id_fkey" FOREIGN KEY (resource_id) REFERENCES resources(id) ON DELETE CASCADE;
ALTER TABLE "resource_bindings" ADD CONSTRAINT "resource_bindings_resource_id_fkey" FOREIGN KEY (resource_id) REFERENCES resources(id) ON DELETE CASCADE;
ALTER TABLE "sync_logs" ADD CONSTRAINT "sync_logs_data_source_id_fkey" FOREIGN KEY (data_source_id) REFERENCES data_sources(id) ON DELETE CASCADE;
ALTER TABLE "tenant_api_keys" ADD CONSTRAINT "tenant_api_keys_tenant_id_fkey" FOREIGN KEY (tenant_id) REFERENCES tenants(id) ON DELETE CASCADE;
ALTER TABLE "users" ADD CONSTRAINT "fk_users_tenant" FOREIGN KEY (tenant_id) REFERENCES tenants(id) ON DELETE SET NULL;
ALTER TABLE "wiki_ingest_map_steps" ADD CONSTRAINT "wiki_ingest_map_steps_pending_op_id_fkey" FOREIGN KEY (pending_op_id) REFERENCES task_pending_ops(id) ON DELETE CASCADE;
ALTER TABLE "wiki_ingest_page_progress" ADD CONSTRAINT "wiki_ingest_page_progress_pending_op_id_fkey" FOREIGN KEY (pending_op_id) REFERENCES task_pending_ops(id) ON DELETE CASCADE;
ALTER TABLE "wiki_ingest_plans" ADD CONSTRAINT "wiki_ingest_plans_pending_op_id_fkey" FOREIGN KEY (pending_op_id) REFERENCES task_pending_ops(id) ON DELETE CASCADE;
ALTER TABLE "wiki_ingest_results" ADD CONSTRAINT "wiki_ingest_results_knowledge_id_fkey" FOREIGN KEY (knowledge_id) REFERENCES knowledges(id) ON DELETE CASCADE;
ALTER TABLE "wiki_page_contributions" ADD CONSTRAINT "wiki_page_contributions_page_id_fkey" FOREIGN KEY (page_id) REFERENCES wiki_pages(id) ON DELETE CASCADE;
CREATE INDEX browser_pairings_expiry ON public.browser_pairings USING btree (expires_at);
CREATE INDEX idx_agent_collaborations_owner ON public.agent_collaborations USING btree (tenant_id, user_id, session_id);
CREATE INDEX idx_agent_collaborations_status ON public.agent_collaborations USING btree (status, updated_at);
CREATE INDEX idx_agent_grants_scope ON public.agent_grants USING btree (tenant_id, scope, scope_id);
CREATE INDEX idx_agent_prompts_message ON public.agent_prompts USING btree (assistant_message_id);
CREATE INDEX idx_agent_prompts_session_status ON public.agent_prompts USING btree (session_id, status);
CREATE INDEX idx_agent_prompts_status_expires ON public.agent_prompts USING btree (status, expires_at);
CREATE INDEX idx_agent_prompts_status_lease ON public.agent_prompts USING btree (status, lease_until);
CREATE INDEX idx_agent_run_suspensions_session ON public.agent_run_suspensions USING btree (session_id);
CREATE INDEX idx_agent_shares_agent_id ON public.agent_shares USING btree (agent_id);
CREATE INDEX idx_agent_shares_deleted_at ON public.agent_shares USING btree (deleted_at);
CREATE INDEX idx_agent_shares_org_id ON public.agent_shares USING btree (organization_id);
CREATE INDEX idx_agent_shares_source_tenant ON public.agent_shares USING btree (source_tenant_id);
CREATE INDEX idx_audit_logs_actor ON public.audit_logs USING btree (actor_user_id);
CREATE INDEX idx_audit_logs_created_at ON public.audit_logs USING btree (created_at);
CREATE INDEX idx_audit_logs_tenant_action ON public.audit_logs USING btree (tenant_id, action);
CREATE INDEX idx_audit_logs_tenant_id_desc ON public.audit_logs USING btree (tenant_id, id DESC);
CREATE INDEX idx_audit_logs_tenant_scope_desc ON public.audit_logs USING btree (tenant_id, scope_type, scope_id, id DESC);
CREATE INDEX idx_auth_tokens_expires_at ON public.auth_tokens USING btree (expires_at);
CREATE INDEX idx_auth_tokens_token ON public.auth_tokens USING btree (token);
CREATE INDEX idx_auth_tokens_token_type ON public.auth_tokens USING btree (token_type);
CREATE INDEX idx_auth_tokens_user_id ON public.auth_tokens USING btree (user_id);
CREATE INDEX idx_automation_runs_automation ON public.automation_runs USING btree (automation_id);
CREATE INDEX idx_automation_runs_status ON public.automation_runs USING btree (status);
CREATE INDEX idx_automations_deleted_at ON public.automations USING btree (deleted_at);
CREATE INDEX idx_automations_due ON public.automations USING btree (enabled, next_run_at);
CREATE INDEX idx_automations_owner ON public.automations USING btree (tenant_id, owner_user_id);
CREATE INDEX idx_chunk_images_caption_trgm ON public.chunk_images USING gin (caption gin_trgm_ops) WITH (fastupdate = off);
CREATE INDEX idx_chunk_images_ocr_trgm ON public.chunk_images USING gin (ocr_text gin_trgm_ops) WITH (fastupdate = off);
CREATE INDEX idx_chunk_images_copies ON public.chunk_images USING btree (knowledge_base_id, tenant_id, image_key, updated_at, chunk_id, image_index);
CREATE INDEX idx_chunk_images_listing ON public.chunk_images USING btree (knowledge_base_id, tenant_id, created_at, chunk_id, image_index);
CREATE INDEX idx_chunk_revisions_tenant_chunk ON public.chunk_revisions USING btree (tenant_id, chunk_id);
CREATE INDEX idx_chunks_kb_tenant ON public.chunks USING btree (knowledge_base_id, tenant_id);
CREATE INDEX idx_chunks_knowledge_enabled ON public.chunks USING btree (knowledge_id, is_enabled, deleted_at);
CREATE INDEX idx_chunks_parent_id ON public.chunks USING btree (parent_chunk_id);
CREATE INDEX idx_chunks_tag ON public.chunks USING btree (tag_id);
CREATE INDEX idx_credential_vault_items_deleted_at ON public.credential_vault_items USING btree (deleted_at);
CREATE INDEX idx_custom_agents_deleted_at ON public.custom_agents USING btree (deleted_at);
CREATE INDEX idx_custom_agents_is_builtin ON public.custom_agents USING btree (is_builtin);
CREATE INDEX idx_custom_agents_tenant_id ON public.custom_agents USING btree (tenant_id);
CREATE INDEX idx_data_sources_deleted_at ON public.data_sources USING btree (deleted_at);
CREATE INDEX idx_data_sources_knowledge_base_id ON public.data_sources USING btree (knowledge_base_id);
CREATE INDEX idx_data_sources_status ON public.data_sources USING btree (status);
CREATE INDEX idx_data_sources_tenant_id ON public.data_sources USING btree (tenant_id);
CREATE INDEX idx_data_sources_type ON public.data_sources USING btree (type);
CREATE INDEX idx_embed_channels_agent ON public.embed_channels USING btree (agent_id);
CREATE INDEX idx_embed_channels_deleted ON public.embed_channels USING btree (deleted_at) WHERE (deleted_at IS NOT NULL);
CREATE INDEX idx_embed_channels_tenant ON public.embed_channels USING btree (tenant_id);
CREATE INDEX idx_fork_snapshot_leases_created_at ON public.fork_snapshot_leases USING btree (created_at);
CREATE INDEX idx_im_channel_deleted ON public.im_channel_sessions USING btree (deleted_at) WHERE (deleted_at IS NOT NULL);
CREATE INDEX idx_im_channel_session ON public.im_channel_sessions USING btree (session_id);
CREATE INDEX idx_im_channel_sessions_channel ON public.im_channel_sessions USING btree (im_channel_id) WHERE ((im_channel_id)::text <> ''::text);
CREATE INDEX idx_im_channel_tenant ON public.im_channel_sessions USING btree (tenant_id);
CREATE INDEX idx_im_channels_agent ON public.im_channels USING btree (agent_id);
CREATE INDEX idx_im_channels_deleted ON public.im_channels USING btree (deleted_at) WHERE (deleted_at IS NOT NULL);
CREATE INDEX idx_im_channels_tenant ON public.im_channels USING btree (tenant_id);
CREATE INDEX idx_kb_shares_deleted_at ON public.kb_shares USING btree (deleted_at);
CREATE INDEX idx_kb_shares_kb_id ON public.kb_shares USING btree (knowledge_base_id);
CREATE INDEX idx_kb_shares_org_id ON public.kb_shares USING btree (organization_id);
CREATE INDEX idx_kb_shares_source_tenant ON public.kb_shares USING btree (source_tenant_id);
CREATE INDEX idx_knowledge_bases_storage_backend ON public.knowledge_bases USING btree (tenant_id, storage_backend_id);
CREATE INDEX idx_knowledge_bases_tenant_creator ON public.knowledge_bases USING btree (tenant_id, creator_id);
CREATE INDEX idx_knowledge_bases_tenant_id ON public.knowledge_bases USING btree (tenant_id);
CREATE INDEX idx_knowledge_bases_tenant_vector_store ON public.knowledge_bases USING btree (tenant_id, vector_store_id);
CREATE INDEX idx_knowledge_tags_kb ON public.knowledge_tags USING btree (tenant_id, knowledge_base_id);
CREATE INDEX idx_knowledges_base_id ON public.knowledges USING btree (knowledge_base_id);
CREATE INDEX idx_knowledges_enable_status ON public.knowledges USING btree (enable_status);
CREATE INDEX idx_knowledges_folder_path ON public.knowledges USING btree (tenant_id, knowledge_base_id, folder_path);
CREATE INDEX idx_knowledges_kb_metadata_external_id ON public.knowledges USING btree (knowledge_base_id, ((metadata ->> 'external_id'::text)) text_pattern_ops) WHERE (deleted_at IS NULL);
CREATE INDEX idx_knowledges_parse_status ON public.knowledges USING btree (parse_status);
CREATE INDEX idx_knowledges_summary_status ON public.knowledges USING btree (summary_status);
CREATE INDEX idx_knowledges_tenant_id ON public.knowledges USING btree (tenant_id);
CREATE INDEX idx_kpspan_knowledge_attempt ON public.knowledge_processing_spans USING btree (knowledge_id, attempt);
CREATE INDEX idx_kpspan_parent ON public.knowledge_processing_spans USING btree (parent_span_id) WHERE (parent_span_id IS NOT NULL);
CREATE INDEX idx_kpspan_status_started ON public.knowledge_processing_spans USING btree (status, started_at);
CREATE INDEX idx_ktr_knowledge ON public.knowledge_tag_relations USING btree (knowledge_id);
CREATE INDEX idx_ktr_tag ON public.knowledge_tag_relations USING btree (tag_id);
CREATE INDEX idx_mcp_endpoints_deleted ON public.mcp_endpoints USING btree (deleted_at) WHERE (deleted_at IS NOT NULL);
CREATE INDEX idx_mcp_endpoints_tenant ON public.mcp_endpoints USING btree (tenant_id);
CREATE INDEX idx_mcp_oauth_clients_service_id ON public.mcp_oauth_clients USING btree (service_id);
CREATE INDEX idx_mcp_oauth_tokens_principal ON public.mcp_oauth_tokens USING btree (principal_type, principal_id);
CREATE INDEX idx_mcp_oauth_tokens_service_id ON public.mcp_oauth_tokens USING btree (service_id);
CREATE INDEX idx_mcp_oauth_tokens_user_id ON public.mcp_oauth_tokens USING btree (user_id);
CREATE INDEX idx_mcp_services_deleted_at ON public.mcp_services USING btree (deleted_at);
CREATE INDEX idx_mcp_services_enabled ON public.mcp_services USING btree (enabled);
CREATE INDEX idx_mcp_services_is_builtin ON public.mcp_services USING btree (is_builtin);
CREATE INDEX idx_mcp_services_tenant_id ON public.mcp_services USING btree (tenant_id);
CREATE INDEX idx_mcp_tool_approvals_service_id ON public.mcp_tool_approvals USING btree (service_id);
CREATE INDEX idx_mem_emb_scope ON public.memory_item_embeddings USING btree (tenant_id, subject_id);
CREATE INDEX idx_mem_emb_search ON public.memory_item_embeddings USING btree (tenant_id, subject_id, model_id, dims);
CREATE INDEX idx_memory_extraction_pending ON public.memory_extraction_sessions USING btree (tenant_id, subject_id, pending, updated_at, session_id);
CREATE INDEX idx_memory_items_key ON public.memory_items USING btree (tenant_id, subject_id, normalized_key);
CREATE INDEX idx_memory_items_scope ON public.memory_items USING btree (tenant_id, subject_id, status);
CREATE INDEX idx_memory_replaces ON public.memory_items USING btree (tenant_id, subject_id, replaces_id, status);
CREATE INDEX idx_memory_tombstones_scope ON public.memory_tombstones USING btree (tenant_id, subject_id);
CREATE INDEX idx_message_artifacts_session_created ON public.message_artifacts USING btree (session_id, created_at);
CREATE INDEX idx_message_artifacts_session_live ON public.message_artifacts USING btree (session_id, created_at) WHERE (deleted_at IS NULL);
CREATE INDEX idx_message_artifacts_url_live ON public.message_artifacts USING btree (url) WHERE (deleted_at IS NULL);
CREATE INDEX idx_message_suggestion_events_session ON public.message_suggestion_events USING btree (tenant_id, session_id, created_at);
CREATE INDEX idx_message_suggestion_events_set ON public.message_suggestion_events USING btree (suggestion_set_id, created_at);
CREATE INDEX idx_message_suggestion_events_type ON public.message_suggestion_events USING btree (event_type, created_at);
CREATE INDEX idx_message_suggestion_sets_session ON public.message_suggestion_sets USING btree (tenant_id, session_id, created_at DESC);
CREATE INDEX idx_message_suggestion_sets_status ON public.message_suggestion_sets USING btree (status, lease_until);
CREATE INDEX idx_messages_agent_id ON public.messages USING btree (agent_id);
CREATE INDEX idx_messages_agent_steps ON public.messages USING gin (agent_steps);
CREATE INDEX idx_messages_knowledge_id ON public.messages USING btree (knowledge_id);
CREATE INDEX idx_messages_live_attachments ON public.messages USING gin (attachments jsonb_path_ops) WHERE (((role)::text = 'user'::text) AND (deleted_at IS NULL));
CREATE INDEX idx_messages_session_created_id ON public.messages USING btree (session_id, created_at DESC, id DESC);
CREATE INDEX idx_messages_session_id ON public.messages USING btree (session_id);
CREATE INDEX idx_model_events_call ON public.model_usage_events USING btree (tenant_id, call_id);
CREATE INDEX idx_model_events_day ON public.model_usage_events USING btree (tenant_id, day, model_id);
CREATE INDEX idx_model_events_time ON public.model_usage_events USING btree (tenant_id, started_ms DESC);
CREATE INDEX idx_models_is_builtin ON public.models USING btree (is_builtin);
CREATE INDEX idx_models_managed_by_yaml ON public.models USING btree (managed_by) WHERE ((managed_by)::text <> ''::text);
CREATE INDEX idx_models_source ON public.models USING btree (source);
CREATE INDEX idx_models_type ON public.models USING btree (type);
CREATE INDEX idx_notifications_user ON public.notifications USING btree (tenant_id, user_id, created_at);
CREATE INDEX idx_org_join_requests_org_id ON public.organization_join_requests USING btree (organization_id);
CREATE INDEX idx_org_join_requests_status ON public.organization_join_requests USING btree (status);
CREATE INDEX idx_org_join_requests_type ON public.organization_join_requests USING btree (request_type);
CREATE INDEX idx_org_join_requests_user_id ON public.organization_join_requests USING btree (user_id);
CREATE INDEX idx_org_members_role_pre_plan3 ON public.organization_members_pre_plan3 USING btree (role);
CREATE INDEX idx_org_members_tenant_id_pre_plan3 ON public.organization_members_pre_plan3 USING btree (tenant_id);
CREATE INDEX idx_org_members_user_id_pre_plan3 ON public.organization_members_pre_plan3 USING btree (user_id);
CREATE INDEX idx_org_tenant_members_by_tenant ON public.organization_tenant_members USING btree (tenant_id);
CREATE INDEX idx_org_tenant_members_role ON public.organization_tenant_members USING btree (organization_id, role);
CREATE INDEX idx_organizations_deleted_at ON public.organizations USING btree (deleted_at);
CREATE INDEX idx_organizations_owner_id ON public.organizations USING btree (owner_id);
CREATE INDEX idx_organizations_owner_tenant ON public.organizations USING btree (owner_tenant_id);
CREATE INDEX idx_resource_access_grants_expires ON public.resource_access_grants USING btree (expires_at);
CREATE INDEX idx_resource_access_grants_resource ON public.resource_access_grants USING btree (resource_id);
CREATE INDEX idx_resource_bindings_owner ON public.resource_bindings USING btree (tenant_id, owner_type, owner_id);
CREATE INDEX idx_resources_backend ON public.resources USING btree (storage_backend_id);
CREATE INDEX idx_resources_tenant ON public.resources USING btree (tenant_id);
CREATE INDEX idx_resources_tenant_content_hash ON public.resources USING btree (tenant_id, content_hash) WHERE ((deleted_at IS NULL) AND ((content_hash)::text <> ''::text));
CREATE INDEX idx_sandbox_user_machines_config ON public.sandbox_user_machines USING btree (config_tenant_id, config_id);
CREATE INDEX idx_sandbox_user_machines_empty ON public.sandbox_user_machines USING btree (empty_since) WHERE (empty_since IS NOT NULL);
CREATE INDEX idx_sandbox_user_machines_owner ON public.sandbox_user_machines USING btree (owner_id, owner_tenant_id);
CREATE INDEX idx_session_sandbox_assignments_cleanup_due ON public.session_sandbox_assignments USING btree (cleanup_due_at) WHERE (cleanup_due_at IS NOT NULL);
CREATE INDEX idx_session_sandbox_assignments_live_machine ON public.session_sandbox_assignments USING btree (machine_digest) WHERE ((released_at IS NULL) AND ((machine_digest)::text <> ''::text));
CREATE INDEX idx_session_secrets_expires_at ON public.session_secrets USING btree (expires_at) WHERE (expires_at IS NOT NULL);
CREATE INDEX idx_sessions_agent_config ON public.sessions USING gin (agent_config);
CREATE INDEX idx_sessions_agent_id ON public.sessions USING btree (agent_id);
CREATE INDEX idx_sessions_context_config ON public.sessions USING gin (context_config);
CREATE INDEX idx_sessions_parent_session_id ON public.sessions USING btree (parent_session_id) WHERE (parent_session_id IS NOT NULL);
CREATE INDEX idx_sessions_tenant_id ON public.sessions USING btree (tenant_id);
CREATE INDEX idx_sessions_tenant_kind_user_updated ON public.sessions USING btree (tenant_id, kind, user_id, updated_at DESC) WHERE (deleted_at IS NULL);
CREATE INDEX idx_sessions_tenant_user_pin ON public.sessions USING btree (tenant_id, user_id, is_pinned DESC, pinned_at DESC, updated_at DESC) WHERE (deleted_at IS NULL);
CREATE INDEX idx_sessions_unconsumed_fork ON public.sessions USING btree (((fork_bootstrap ->> 'snapshot_id'::text))) WHERE ((fork_bootstrap IS NOT NULL) AND ((fork_bootstrap ->> 'consumed_at'::text) IS NULL));
CREATE INDEX idx_storage_backends_tenant ON public.storage_backends USING btree (tenant_id);
CREATE INDEX idx_sync_logs_data_source_id ON public.sync_logs USING btree (data_source_id);
CREATE INDEX idx_sync_logs_started_at ON public.sync_logs USING btree (started_at);
CREATE INDEX idx_sync_logs_status ON public.sync_logs USING btree (status);
CREATE INDEX idx_sync_logs_tenant_id ON public.sync_logs USING btree (tenant_id);
CREATE INDEX idx_system_settings_category ON public.system_settings USING btree (category);
CREATE INDEX idx_task_dead_letters_scope ON public.task_dead_letters USING btree (scope, scope_id, failed_at DESC);
CREATE INDEX idx_task_dead_letters_task_type ON public.task_dead_letters USING btree (task_type, failed_at DESC);
CREATE INDEX idx_task_dead_letters_tenant ON public.task_dead_letters USING btree (tenant_id, failed_at DESC);
CREATE INDEX idx_task_pending_ops_scope ON public.task_pending_ops USING btree (task_type, scope, scope_id, id);
CREATE INDEX idx_task_pending_ops_tenant ON public.task_pending_ops USING btree (tenant_id);
CREATE INDEX idx_temporary_documents_expires ON public.temporary_documents USING btree (expires_at);
CREATE INDEX idx_temporary_documents_scope ON public.temporary_documents USING btree (tenant_id, session_id);
CREATE INDEX idx_temporary_documents_status ON public.temporary_documents USING btree (status);
CREATE INDEX idx_tenant_api_keys_revoked_at ON public.tenant_api_keys USING btree (revoked_at);
CREATE INDEX idx_tenant_api_keys_scope_type ON public.tenant_api_keys USING btree (scope_type);
CREATE INDEX idx_tenant_api_keys_tenant ON public.tenant_api_keys USING btree (tenant_id);
CREATE INDEX idx_tenant_disabled_shared_agents_tenant_id ON public.tenant_disabled_shared_agents USING btree (tenant_id);
CREATE INDEX idx_tenant_invitations_invitee ON public.tenant_invitations USING btree (invitee_user_id) WHERE (deleted_at IS NULL);
CREATE INDEX idx_tenant_invitations_tenant ON public.tenant_invitations USING btree (tenant_id) WHERE (deleted_at IS NULL);
CREATE INDEX idx_tenant_members_tenant_role ON public.tenant_members USING btree (tenant_id, role) WHERE (deleted_at IS NULL);
CREATE INDEX idx_tenant_members_user ON public.tenant_members USING btree (user_id) WHERE (deleted_at IS NULL);
CREATE INDEX idx_tenant_sandbox_configs_tenant ON public.tenant_sandbox_configs USING btree (tenant_id) WHERE (deleted_at IS NULL);
CREATE INDEX idx_tenant_skill_snapshots_config ON public.tenant_skill_snapshots USING btree (sandbox_config_id);
CREATE INDEX idx_tenant_skill_snapshots_state ON public.tenant_skill_snapshots USING btree (state);
CREATE INDEX idx_tenant_skills_catalog ON public.tenant_skills USING btree (catalog_id);
CREATE INDEX idx_tenants_agent_config ON public.tenants USING gin (agent_config);
CREATE INDEX idx_tenants_status ON public.tenants USING btree (status);
CREATE INDEX idx_user_env_var_config ON public.tenant_user_env_vars USING btree (tenant_id, sandbox_config_id);
CREATE INDEX idx_user_env_var_skill ON public.tenant_user_env_vars USING btree (tenant_id, skill_id);
CREATE INDEX idx_user_kb_pins_user_tenant_pinned_at ON public.user_kb_pins USING btree (tenant_id, user_id, pinned_at DESC);
CREATE INDEX idx_user_resource_favorites_tenant_id ON public.user_resource_favorites USING btree (tenant_id);
CREATE INDEX idx_user_resource_favorites_user_tenant_type_created_at ON public.user_resource_favorites USING btree (user_id, tenant_id, resource_type, created_at DESC);
CREATE INDEX idx_users_deleted_at ON public.users USING btree (deleted_at);
CREATE INDEX idx_users_email ON public.users USING btree (email);
CREATE INDEX idx_users_is_system_admin ON public.users USING btree (is_system_admin);
CREATE INDEX idx_users_tenant_id ON public.users USING btree (tenant_id);
CREATE INDEX idx_users_username ON public.users USING btree (username);
CREATE INDEX idx_vector_stores_deleted_at ON public.vector_stores USING btree (deleted_at);
CREATE INDEX idx_vector_stores_engine_type ON public.vector_stores USING btree (engine_type);
CREATE INDEX idx_vector_stores_tenant_id ON public.vector_stores USING btree (tenant_id);
CREATE INDEX idx_web_search_providers_deleted_at ON public.web_search_providers USING btree (deleted_at);
CREATE INDEX idx_web_search_providers_provider ON public.web_search_providers USING btree (provider);
CREATE INDEX idx_web_search_providers_tenant_id ON public.web_search_providers USING btree (tenant_id);
CREATE INDEX idx_wiki_folders_deleted_at ON public.wiki_folders USING btree (deleted_at);
CREATE INDEX idx_wiki_folders_parent ON public.wiki_folders USING btree (knowledge_base_id, parent_id);
CREATE INDEX idx_wiki_page_issues_knowledge_base_id ON public.wiki_page_issues USING btree (knowledge_base_id);
CREATE INDEX idx_wiki_page_issues_slug ON public.wiki_page_issues USING btree (slug);
CREATE INDEX idx_wiki_page_issues_status ON public.wiki_page_issues USING btree (status);
CREATE INDEX idx_wiki_page_issues_tenant_id ON public.wiki_page_issues USING btree (tenant_id);
CREATE INDEX idx_wiki_page_revisions_kb_slug ON public.wiki_page_revisions USING btree (knowledge_base_id, slug);
CREATE INDEX idx_wiki_pages_deleted_at ON public.wiki_pages USING btree (deleted_at);
CREATE INDEX idx_wiki_pages_folder ON public.wiki_pages USING btree (knowledge_base_id, folder_id);
CREATE INDEX idx_wiki_pages_kb_id ON public.wiki_pages USING btree (knowledge_base_id);
CREATE INDEX idx_wiki_pages_page_type ON public.wiki_pages USING btree (knowledge_base_id, page_type);
CREATE INDEX idx_wiki_pages_source_refs ON public.wiki_pages USING gin (source_refs jsonb_path_ops);
CREATE INDEX idx_wiki_pages_title_trgm ON public.wiki_pages USING gin (lower(title) gin_trgm_ops);
CREATE INDEX idx_wiki_pages_tenant_id ON public.wiki_pages USING btree (tenant_id);
CREATE UNIQUE INDEX idx_agent_collaborations_active_parent ON public.agent_collaborations USING btree (tenant_id, user_id, session_id) WHERE ((status)::text = ANY ((ARRAY['active'::character varying, 'cancelling'::character varying])::text[]));
CREATE UNIQUE INDEX idx_agent_grants_key ON public.agent_grants USING btree (tenant_id, user_id, scope, scope_id, grant_key);
CREATE UNIQUE INDEX idx_agent_shares_agent_org ON public.agent_shares USING btree (agent_id, source_tenant_id, organization_id) WHERE (deleted_at IS NULL);
CREATE UNIQUE INDEX idx_automation_runs_slot ON public.automation_runs USING btree (automation_id, scheduled_at, trigger_kind);
CREATE UNIQUE INDEX idx_channel_lookup ON public.im_channel_sessions USING btree (platform, user_id, chat_id, tenant_id, agent_id) WHERE ((deleted_at IS NULL) AND ((thread_id)::text = ''::text));
CREATE UNIQUE INDEX idx_channel_thread_lookup ON public.im_channel_sessions USING btree (platform, chat_id, thread_id, tenant_id, agent_id) WHERE ((deleted_at IS NULL) AND ((thread_id)::text <> ''::text));
CREATE UNIQUE INDEX idx_chunk_revisions_chunk_revision ON public.chunk_revisions USING btree (chunk_id, revision);
CREATE UNIQUE INDEX idx_chunks_seq_id ON public.chunks USING btree (seq_id);
CREATE UNIQUE INDEX idx_embed_channels_publish_token ON public.embed_channels USING btree (publish_token) WHERE (((publish_token)::text <> ''::text) AND (deleted_at IS NULL));
CREATE UNIQUE INDEX idx_im_channels_bot_identity ON public.im_channels USING btree (bot_identity) WHERE ((deleted_at IS NULL) AND ((bot_identity)::text <> ''::text));
CREATE UNIQUE INDEX idx_kb_shares_kb_org ON public.kb_shares USING btree (knowledge_base_id, organization_id) WHERE (deleted_at IS NULL);
CREATE UNIQUE INDEX idx_knowledge_tags_kb_name ON public.knowledge_tags USING btree (tenant_id, knowledge_base_id, name);
CREATE UNIQUE INDEX idx_knowledge_tags_seq_id ON public.knowledge_tags USING btree (seq_id);
CREATE UNIQUE INDEX idx_mcp_endpoints_token_hash ON public.mcp_endpoints USING btree (token_hash) WHERE (((token_hash)::text <> ''::text) AND (deleted_at IS NULL));
CREATE UNIQUE INDEX idx_mcp_oauth_clients_tenant_svc ON public.mcp_oauth_clients USING btree (tenant_id, service_id);
CREATE UNIQUE INDEX idx_mcp_oauth_tokens_tenant_principal_svc ON public.mcp_oauth_tokens USING btree (tenant_id, principal_type, principal_id, service_id);
CREATE UNIQUE INDEX idx_mcp_tool_approvals_tenant_svc_tool ON public.mcp_tool_approvals USING btree (tenant_id, service_id, tool_name);
CREATE UNIQUE INDEX idx_mem_affinity_scope ON public.memory_doc_affinity USING btree (tenant_id, subject_id, knowledge_id);
CREATE UNIQUE INDEX idx_mem_tomb_fp ON public.memory_tombstones USING btree (tenant_id, subject_id, fingerprint);
CREATE UNIQUE INDEX idx_mem_topic_scope ON public.memory_topic_stats USING btree (tenant_id, subject_id, normalized_key);
CREATE UNIQUE INDEX idx_memory_subjects_scope ON public.memory_subjects USING btree (tenant_id, subject_id);
CREATE UNIQUE INDEX idx_message_artifacts_message_position ON public.message_artifacts USING btree (message_id, "position");
CREATE UNIQUE INDEX idx_message_suggestion_sets_cache_key ON public.message_suggestion_sets USING btree (tenant_id, assistant_message_id, placement, config_hash, locale);
CREATE UNIQUE INDEX idx_org_join_requests_org_user_pending ON public.organization_join_requests USING btree (organization_id, user_id) WHERE ((status)::text = 'pending'::text);
CREATE UNIQUE INDEX idx_org_members_org_user_pre_plan3 ON public.organization_members_pre_plan3 USING btree (organization_id, user_id);
CREATE UNIQUE INDEX idx_org_tenant_members_unique ON public.organization_tenant_members USING btree (organization_id, tenant_id);
CREATE UNIQUE INDEX idx_organizations_invite_code ON public.organizations USING btree (invite_code) WHERE ((invite_code IS NOT NULL) AND (deleted_at IS NULL));
CREATE UNIQUE INDEX idx_resource_bindings_unique ON public.resource_bindings USING btree (resource_id, owner_type, owner_id, relation);
CREATE UNIQUE INDEX idx_resources_tenant_location ON public.resources USING btree (tenant_id, location_hash) WHERE (deleted_at IS NULL);
CREATE UNIQUE INDEX idx_storage_backends_legacy_alias ON public.storage_backends USING btree (tenant_id, provider) WHERE ((deleted_at IS NULL) AND (legacy_alias = true));
CREATE UNIQUE INDEX idx_storage_backends_name_tenant ON public.storage_backends USING btree (tenant_id, name) WHERE (deleted_at IS NULL);
CREATE UNIQUE INDEX idx_tenant_invitations_token ON public.tenant_invitations USING btree (token) WHERE (((token)::text <> ''::text) AND (deleted_at IS NULL));
CREATE UNIQUE INDEX idx_tenant_invitations_unique_pending ON public.tenant_invitations USING btree (tenant_id, invitee_user_id) WHERE (((status)::text = 'pending'::text) AND (deleted_at IS NULL) AND ((invitee_user_id)::text <> ''::text));
CREATE UNIQUE INDEX idx_tenant_members_user_tenant_unique ON public.tenant_members USING btree (user_id, tenant_id) WHERE (deleted_at IS NULL);
CREATE UNIQUE INDEX idx_vector_stores_name_tenant ON public.vector_stores USING btree (name, tenant_id) WHERE (deleted_at IS NULL);
CREATE UNIQUE INDEX idx_wiki_folders_parent_name ON public.wiki_folders USING btree (knowledge_base_id, parent_id, name) WHERE (deleted_at IS NULL);
CREATE UNIQUE INDEX idx_wiki_page_revisions_page_version ON public.wiki_page_revisions USING btree (page_id, version);
CREATE UNIQUE INDEX idx_wiki_pages_kb_slug ON public.wiki_pages USING btree (knowledge_base_id, slug) WHERE (deleted_at IS NULL);
CREATE UNIQUE INDEX uq_credential_vault_items_owner_site_user ON public.credential_vault_items USING btree (tenant_id, user_id, site, username) WHERE (deleted_at IS NULL);
CREATE UNIQUE INDEX uq_org_join_requests_pending_per_tenant ON public.organization_join_requests USING btree (organization_id, tenant_id, request_type) WHERE ((status)::text = 'pending'::text);
CREATE UNIQUE INDEX uq_tenant_sandbox_configs_tenant_name ON public.tenant_sandbox_configs USING btree (tenant_id, name) WHERE (deleted_at IS NULL);
CREATE UNIQUE INDEX uq_tenant_skill_catalog_name ON public.tenant_skill_catalog USING btree (tenant_id, name) WHERE (deleted_at IS NULL);
CREATE UNIQUE INDEX uq_tenant_skills_config_name ON public.tenant_skills USING btree (sandbox_config_id, name) WHERE (deleted_at IS NULL);
CREATE UNIQUE INDEX uq_user_env_var ON public.tenant_user_env_vars USING btree (tenant_id, principal_type, principal_id, sandbox_config_id, skill_id, name);
CREATE OR REPLACE FUNCTION public.chunk_images_try_jsonb(raw TEXT) RETURNS JSONB
LANGUAGE plpgsql IMMUTABLE AS $$
BEGIN
    IF raw IS NULL OR raw NOT LIKE '[%' THEN
        RETURN NULL;
    END IF;
    RETURN raw::jsonb;
EXCEPTION WHEN others THEN
    RETURN NULL;
END $$;
CREATE OR REPLACE FUNCTION public.chunk_images_sync()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
DECLARE
    doc JSONB;
BEGIN
    IF TG_OP = 'UPDATE' AND OLD.deleted_at IS NULL AND NEW.deleted_at IS NULL
       AND OLD.image_info IS NOT DISTINCT FROM NEW.image_info
       AND OLD.tenant_id = NEW.tenant_id AND OLD.knowledge_base_id = NEW.knowledge_base_id
       AND OLD.knowledge_id = NEW.knowledge_id AND OLD.chunk_type IS NOT DISTINCT FROM NEW.chunk_type THEN
        UPDATE chunk_images
        SET is_enabled = NEW.is_enabled, status = COALESCE(NEW.status, 0),
            created_at = NEW.created_at, updated_at = NEW.updated_at
        WHERE chunk_id = NEW.id;
        RETURN NULL;
    END IF;

    IF TG_OP <> 'INSERT' THEN
        DELETE FROM chunk_images WHERE chunk_id = OLD.id;
    END IF;
    IF TG_OP <> 'DELETE' AND NEW.deleted_at IS NULL THEN
        doc := chunk_images_try_jsonb(NEW.image_info);
        IF jsonb_typeof(doc) = 'array' THEN
            INSERT INTO chunk_images (
                chunk_id, image_index, tenant_id, knowledge_base_id, knowledge_id, chunk_type,
                image_key, url, original_url, caption, ocr_text, attrs,
                is_enabled, status, created_at, updated_at
            )
            SELECT NEW.id, (e.idx - 1)::int, NEW.tenant_id, NEW.knowledge_base_id, NEW.knowledge_id,
                   COALESCE(NEW.chunk_type, ''),
                   COALESCE(NULLIF(e.img->>'url', ''), NULLIF(e.img->>'original_url', ''),
                            NEW.id || '#' || (e.idx - 1)),
                   COALESCE(e.img->>'url', ''), COALESCE(e.img->>'original_url', ''),
                   COALESCE(e.img->>'caption', ''), COALESCE(e.img->>'ocr_text', ''),
                   CASE WHEN jsonb_typeof(e.img->'attrs'->'attrs') = 'object'
                        THEN e.img->'attrs'->'attrs' ELSE '{}'::jsonb END,
                   NEW.is_enabled, COALESCE(NEW.status, 0), NEW.created_at, NEW.updated_at
            FROM jsonb_array_elements(doc) WITH ORDINALITY AS e(img, idx)
            WHERE jsonb_typeof(e.img) = 'object';
        END IF;
    END IF;
    RETURN NULL;
END $function$;
CREATE OR REPLACE FUNCTION public.wiki_drop_deleted_contributions()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
BEGIN
    DELETE FROM wiki_page_contributions WHERE page_id = NEW.id;
    RETURN NEW;
END;
$function$;
CREATE OR REPLACE FUNCTION public.wiki_source_attempt_fence()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
BEGIN
    PERFORM pg_advisory_xact_lock_shared(
        hashtextextended(
            'weknora:wiki-source-attempt:' || TG_RELID::text || ':' || NEW.knowledge_id,
            0
        )
    );
    RETURN NEW;
END;
$function$;
CREATE OR REPLACE FUNCTION public.update_mcp_services_updated_at()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
BEGIN
    NEW.updated_at = CURRENT_TIMESTAMP;
    RETURN NEW;
END;
$function$;
CREATE TRIGGER trigger_mcp_services_updated_at BEFORE UPDATE ON public.mcp_services FOR EACH ROW EXECUTE PROCEDURE update_mcp_services_updated_at();
CREATE TRIGGER trg_chunk_images_insert AFTER INSERT ON public.chunks FOR EACH ROW WHEN ((new.image_info ~~ '[%'::text)) EXECUTE PROCEDURE chunk_images_sync();
CREATE TRIGGER trg_chunk_images_update AFTER UPDATE ON public.chunks FOR EACH ROW WHEN ((((old.image_info ~~ '[%'::text) OR (new.image_info ~~ '[%'::text)) AND ((old.image_info IS DISTINCT FROM new.image_info) OR (old.is_enabled IS DISTINCT FROM new.is_enabled) OR (old.status IS DISTINCT FROM new.status) OR (old.deleted_at IS DISTINCT FROM new.deleted_at) OR (old.tenant_id IS DISTINCT FROM new.tenant_id) OR ((old.knowledge_base_id)::text IS DISTINCT FROM (new.knowledge_base_id)::text) OR ((old.knowledge_id)::text IS DISTINCT FROM (new.knowledge_id)::text) OR ((old.chunk_type)::text IS DISTINCT FROM (new.chunk_type)::text) OR (old.created_at IS DISTINCT FROM new.created_at) OR (old.updated_at IS DISTINCT FROM new.updated_at)))) EXECUTE PROCEDURE chunk_images_sync();
CREATE TRIGGER trg_chunk_images_delete AFTER DELETE ON public.chunks FOR EACH ROW WHEN ((old.image_info ~~ '[%'::text)) EXECUTE PROCEDURE chunk_images_sync();
CREATE TRIGGER trg_wiki_source_attempt_fence BEFORE INSERT OR UPDATE OF knowledge_id, attempt ON public.knowledge_processing_spans FOR EACH ROW EXECUTE PROCEDURE wiki_source_attempt_fence();
CREATE TRIGGER trg_wiki_drop_deleted_contributions AFTER UPDATE OF deleted_at ON public.wiki_pages FOR EACH ROW WHEN (((old.deleted_at IS NULL) AND (new.deleted_at IS NOT NULL))) EXECUTE PROCEDURE wiki_drop_deleted_contributions();
INSERT INTO model_catalog_configs VALUES ('1','0','{"providers": {}}','[]','','2026-12-25T11:43:51.695101+08:00');
-- Apply once to an empty, dedicated openGauss PG-compatible database.
CREATE TABLE embeddings (
 id bigserial PRIMARY KEY, created_at timestamptz DEFAULT CURRENT_TIMESTAMP,
 updated_at timestamptz DEFAULT CURRENT_TIMESTAMP,
 source_id varchar(128) NOT NULL, source_type integer NOT NULL,
 chunk_id varchar(64) NOT NULL, knowledge_id varchar(64) NOT NULL,
 knowledge_base_id varchar(64) NOT NULL, tag_id varchar(64),
 content text NOT NULL, dimension integer NOT NULL, embedding halfvec,
 is_enabled boolean DEFAULT true, UNIQUE(source_id,source_type)
) WITH (storage_type=astore);
CREATE INDEX embeddings_content_bm25 ON embeddings USING bm25(content) WITH (positions=on);
CREATE INDEX embeddings_kb ON embeddings(knowledge_base_id,knowledge_id);
CREATE INDEX embeddings_chunk ON embeddings(chunk_id);
-- Repeat for each model dimension in a maintenance window. Example for 1024.
CREATE INDEX embeddings_hnsw_1024 ON embeddings USING hnsw
 ((embedding::halfvec(1024)) halfvec_cosine_ops)
 WITH (m=16,ef_construction=64) WHERE dimension=1024;

ALTER TABLE memory_item_embeddings ADD COLUMN embedding halfvec;
