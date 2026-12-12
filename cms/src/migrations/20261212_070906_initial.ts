import { MigrateUpArgs, MigrateDownArgs, sql } from '@payloadcms/db-postgres'

export async function up({ db, payload, req }: MigrateUpArgs): Promise<void> {
  await db.execute(sql`
   CREATE TYPE "public"."enum_landmarks_era_layers_era" AS ENUM('prehistoricAndAncient', 'dutchAndSpanish', 'mingQing', 'japaneseEra', 'modernHeritage', 'worldWonders');
  CREATE TYPE "public"."enum_landmarks_era" AS ENUM('prehistoricAndAncient', 'dutchAndSpanish', 'mingQing', 'japaneseEra', 'modernHeritage', 'worldWonders');
  CREATE TYPE "public"."enum_landmarks_category" AS ENUM('UNESCO 世界遺產', '國定古蹟', '國定考古遺址', '直轄市定古蹟', '縣(市)定古蹟', '歷史建築', '歷史風貌特定專用區');
  CREATE TYPE "public"."enum_landmarks_continent" AS ENUM('亞洲', '歐洲', '非洲', '北美洲', '南美洲', '大洋洲');
  CREATE TYPE "public"."enum_landmarks_status" AS ENUM('draft', 'published');
  CREATE TYPE "public"."enum__landmarks_v_version_era_layers_era" AS ENUM('prehistoricAndAncient', 'dutchAndSpanish', 'mingQing', 'japaneseEra', 'modernHeritage', 'worldWonders');
  CREATE TYPE "public"."enum__landmarks_v_version_era" AS ENUM('prehistoricAndAncient', 'dutchAndSpanish', 'mingQing', 'japaneseEra', 'modernHeritage', 'worldWonders');
  CREATE TYPE "public"."enum__landmarks_v_version_category" AS ENUM('UNESCO 世界遺產', '國定古蹟', '國定考古遺址', '直轄市定古蹟', '縣(市)定古蹟', '歷史建築', '歷史風貌特定專用區');
  CREATE TYPE "public"."enum__landmarks_v_version_continent" AS ENUM('亞洲', '歐洲', '非洲', '北美洲', '南美洲', '大洋洲');
  CREATE TYPE "public"."enum__landmarks_v_version_status" AS ENUM('draft', 'published');
  CREATE TYPE "public"."enum_users_role" AS ENUM('admin', 'editor');
  CREATE TABLE "landmarks_architectural_highlights" (
  	"_order" integer NOT NULL,
  	"_parent_id" integer NOT NULL,
  	"id" varchar PRIMARY KEY NOT NULL,
  	"text" varchar
  );
  
  CREATE TABLE "landmarks_era_layers" (
  	"_order" integer NOT NULL,
  	"_parent_id" integer NOT NULL,
  	"id" varchar PRIMARY KEY NOT NULL,
  	"layer_id" varchar,
  	"period_label" varchar,
  	"title" varchar,
  	"description" varchar,
  	"era" "enum_landmarks_era_layers_era",
  	"year_numeric" numeric
  );
  
  CREATE TABLE "landmarks" (
  	"id" serial PRIMARY KEY NOT NULL,
  	"landmark_id" varchar,
  	"name" varchar,
  	"subtitle" varchar,
  	"era" "enum_landmarks_era",
  	"category" "enum_landmarks_category",
  	"year_built" varchar,
  	"year_built_numeric" numeric,
  	"cover_image_id" integer,
  	"coordinate_latitude" numeric,
  	"coordinate_longitude" numeric,
  	"unlock_radius_meters" numeric DEFAULT 80,
  	"region" varchar,
  	"city" varchar,
  	"country" varchar DEFAULT '臺灣',
  	"continent" "enum_landmarks_continent" DEFAULT '亞洲',
  	"address" varchar,
  	"summary" varchar,
  	"full_story" varchar,
  	"fun_fact" varchar,
  	"certificate_title" varchar,
  	"badge_icon_name" varchar DEFAULT 'building.columns.fill',
  	"source_attribution" varchar,
  	"updated_at" timestamp(3) with time zone DEFAULT now() NOT NULL,
  	"created_at" timestamp(3) with time zone DEFAULT now() NOT NULL,
  	"_status" "enum_landmarks_status" DEFAULT 'draft'
  );
  
  CREATE TABLE "_landmarks_v_version_architectural_highlights" (
  	"_order" integer NOT NULL,
  	"_parent_id" integer NOT NULL,
  	"id" serial PRIMARY KEY NOT NULL,
  	"text" varchar,
  	"_uuid" varchar
  );
  
  CREATE TABLE "_landmarks_v_version_era_layers" (
  	"_order" integer NOT NULL,
  	"_parent_id" integer NOT NULL,
  	"id" serial PRIMARY KEY NOT NULL,
  	"layer_id" varchar,
  	"period_label" varchar,
  	"title" varchar,
  	"description" varchar,
  	"era" "enum__landmarks_v_version_era_layers_era",
  	"year_numeric" numeric,
  	"_uuid" varchar
  );
  
  CREATE TABLE "_landmarks_v" (
  	"id" serial PRIMARY KEY NOT NULL,
  	"parent_id" integer,
  	"version_landmark_id" varchar,
  	"version_name" varchar,
  	"version_subtitle" varchar,
  	"version_era" "enum__landmarks_v_version_era",
  	"version_category" "enum__landmarks_v_version_category",
  	"version_year_built" varchar,
  	"version_year_built_numeric" numeric,
  	"version_cover_image_id" integer,
  	"version_coordinate_latitude" numeric,
  	"version_coordinate_longitude" numeric,
  	"version_unlock_radius_meters" numeric DEFAULT 80,
  	"version_region" varchar,
  	"version_city" varchar,
  	"version_country" varchar DEFAULT '臺灣',
  	"version_continent" "enum__landmarks_v_version_continent" DEFAULT '亞洲',
  	"version_address" varchar,
  	"version_summary" varchar,
  	"version_full_story" varchar,
  	"version_fun_fact" varchar,
  	"version_certificate_title" varchar,
  	"version_badge_icon_name" varchar DEFAULT 'building.columns.fill',
  	"version_source_attribution" varchar,
  	"version_updated_at" timestamp(3) with time zone,
  	"version_created_at" timestamp(3) with time zone,
  	"version__status" "enum__landmarks_v_version_status" DEFAULT 'draft',
  	"created_at" timestamp(3) with time zone DEFAULT now() NOT NULL,
  	"updated_at" timestamp(3) with time zone DEFAULT now() NOT NULL,
  	"latest" boolean
  );
  
  CREATE TABLE "media" (
  	"id" serial PRIMARY KEY NOT NULL,
  	"alt" varchar NOT NULL,
  	"credit" varchar NOT NULL,
  	"_objectkey" varchar,
  	"updated_at" timestamp(3) with time zone DEFAULT now() NOT NULL,
  	"created_at" timestamp(3) with time zone DEFAULT now() NOT NULL,
  	"url" varchar,
  	"thumbnail_u_r_l" varchar,
  	"filename" varchar,
  	"mime_type" varchar,
  	"filesize" numeric,
  	"width" numeric,
  	"height" numeric,
  	"focal_x" numeric,
  	"focal_y" numeric
  );
  
  CREATE TABLE "users_sessions" (
  	"_order" integer NOT NULL,
  	"_parent_id" integer NOT NULL,
  	"id" varchar PRIMARY KEY NOT NULL,
  	"created_at" timestamp(3) with time zone,
  	"expires_at" timestamp(3) with time zone NOT NULL
  );
  
  CREATE TABLE "users" (
  	"id" serial PRIMARY KEY NOT NULL,
  	"name" varchar,
  	"role" "enum_users_role" DEFAULT 'editor' NOT NULL,
  	"updated_at" timestamp(3) with time zone DEFAULT now() NOT NULL,
  	"created_at" timestamp(3) with time zone DEFAULT now() NOT NULL,
  	"enable_a_p_i_key" boolean,
  	"api_key" varchar,
  	"api_key_index" varchar,
  	"email" varchar NOT NULL,
  	"reset_password_token" varchar,
  	"reset_password_expiration" timestamp(3) with time zone,
  	"salt" varchar,
  	"hash" varchar,
  	"reset_password_requested_at" timestamp(3) with time zone,
  	"login_attempts" numeric DEFAULT 0,
  	"lock_until" timestamp(3) with time zone
  );
  
  CREATE TABLE "payload_kv" (
  	"id" serial PRIMARY KEY NOT NULL,
  	"key" varchar NOT NULL,
  	"data" jsonb NOT NULL
  );
  
  CREATE TABLE "payload_locked_documents" (
  	"id" serial PRIMARY KEY NOT NULL,
  	"global_slug" varchar,
  	"updated_at" timestamp(3) with time zone DEFAULT now() NOT NULL,
  	"created_at" timestamp(3) with time zone DEFAULT now() NOT NULL
  );
  
  CREATE TABLE "payload_locked_documents_rels" (
  	"id" serial PRIMARY KEY NOT NULL,
  	"order" integer,
  	"parent_id" integer NOT NULL,
  	"path" varchar NOT NULL,
  	"landmarks_id" integer,
  	"media_id" integer,
  	"users_id" integer
  );
  
  CREATE TABLE "payload_preferences" (
  	"id" serial PRIMARY KEY NOT NULL,
  	"key" varchar,
  	"value" jsonb,
  	"updated_at" timestamp(3) with time zone DEFAULT now() NOT NULL,
  	"created_at" timestamp(3) with time zone DEFAULT now() NOT NULL
  );
  
  CREATE TABLE "payload_preferences_rels" (
  	"id" serial PRIMARY KEY NOT NULL,
  	"order" integer,
  	"parent_id" integer NOT NULL,
  	"path" varchar NOT NULL,
  	"users_id" integer
  );
  
  CREATE TABLE "payload_migrations" (
  	"id" serial PRIMARY KEY NOT NULL,
  	"name" varchar,
  	"batch" numeric,
  	"updated_at" timestamp(3) with time zone DEFAULT now() NOT NULL,
  	"created_at" timestamp(3) with time zone DEFAULT now() NOT NULL
  );
  
  ALTER TABLE "landmarks_architectural_highlights" ADD CONSTRAINT "landmarks_architectural_highlights_parent_id_fk" FOREIGN KEY ("_parent_id") REFERENCES "public"."landmarks"("id") ON DELETE cascade ON UPDATE no action;
  ALTER TABLE "landmarks_era_layers" ADD CONSTRAINT "landmarks_era_layers_parent_id_fk" FOREIGN KEY ("_parent_id") REFERENCES "public"."landmarks"("id") ON DELETE cascade ON UPDATE no action;
  ALTER TABLE "landmarks" ADD CONSTRAINT "landmarks_cover_image_id_media_id_fk" FOREIGN KEY ("cover_image_id") REFERENCES "public"."media"("id") ON DELETE set null ON UPDATE no action;
  ALTER TABLE "_landmarks_v_version_architectural_highlights" ADD CONSTRAINT "_landmarks_v_version_architectural_highlights_parent_id_fk" FOREIGN KEY ("_parent_id") REFERENCES "public"."_landmarks_v"("id") ON DELETE cascade ON UPDATE no action;
  ALTER TABLE "_landmarks_v_version_era_layers" ADD CONSTRAINT "_landmarks_v_version_era_layers_parent_id_fk" FOREIGN KEY ("_parent_id") REFERENCES "public"."_landmarks_v"("id") ON DELETE cascade ON UPDATE no action;
  ALTER TABLE "_landmarks_v" ADD CONSTRAINT "_landmarks_v_parent_id_landmarks_id_fk" FOREIGN KEY ("parent_id") REFERENCES "public"."landmarks"("id") ON DELETE set null ON UPDATE no action;
  ALTER TABLE "_landmarks_v" ADD CONSTRAINT "_landmarks_v_version_cover_image_id_media_id_fk" FOREIGN KEY ("version_cover_image_id") REFERENCES "public"."media"("id") ON DELETE set null ON UPDATE no action;
  ALTER TABLE "users_sessions" ADD CONSTRAINT "users_sessions_parent_id_fk" FOREIGN KEY ("_parent_id") REFERENCES "public"."users"("id") ON DELETE cascade ON UPDATE no action;
  ALTER TABLE "payload_locked_documents_rels" ADD CONSTRAINT "payload_locked_documents_rels_parent_fk" FOREIGN KEY ("parent_id") REFERENCES "public"."payload_locked_documents"("id") ON DELETE cascade ON UPDATE no action;
  ALTER TABLE "payload_locked_documents_rels" ADD CONSTRAINT "payload_locked_documents_rels_landmarks_fk" FOREIGN KEY ("landmarks_id") REFERENCES "public"."landmarks"("id") ON DELETE cascade ON UPDATE no action;
  ALTER TABLE "payload_locked_documents_rels" ADD CONSTRAINT "payload_locked_documents_rels_media_fk" FOREIGN KEY ("media_id") REFERENCES "public"."media"("id") ON DELETE cascade ON UPDATE no action;
  ALTER TABLE "payload_locked_documents_rels" ADD CONSTRAINT "payload_locked_documents_rels_users_fk" FOREIGN KEY ("users_id") REFERENCES "public"."users"("id") ON DELETE cascade ON UPDATE no action;
  ALTER TABLE "payload_preferences_rels" ADD CONSTRAINT "payload_preferences_rels_parent_fk" FOREIGN KEY ("parent_id") REFERENCES "public"."payload_preferences"("id") ON DELETE cascade ON UPDATE no action;
  ALTER TABLE "payload_preferences_rels" ADD CONSTRAINT "payload_preferences_rels_users_fk" FOREIGN KEY ("users_id") REFERENCES "public"."users"("id") ON DELETE cascade ON UPDATE no action;
  CREATE INDEX "landmarks_architectural_highlights_order_idx" ON "landmarks_architectural_highlights" USING btree ("_order");
  CREATE INDEX "landmarks_architectural_highlights_parent_id_idx" ON "landmarks_architectural_highlights" USING btree ("_parent_id");
  CREATE INDEX "landmarks_era_layers_order_idx" ON "landmarks_era_layers" USING btree ("_order");
  CREATE INDEX "landmarks_era_layers_parent_id_idx" ON "landmarks_era_layers" USING btree ("_parent_id");
  CREATE UNIQUE INDEX "landmarks_landmark_id_idx" ON "landmarks" USING btree ("landmark_id");
  CREATE INDEX "landmarks_cover_image_idx" ON "landmarks" USING btree ("cover_image_id");
  CREATE INDEX "landmarks_updated_at_idx" ON "landmarks" USING btree ("updated_at");
  CREATE INDEX "landmarks_created_at_idx" ON "landmarks" USING btree ("created_at");
  CREATE INDEX "landmarks__status_idx" ON "landmarks" USING btree ("_status");
  CREATE INDEX "_landmarks_v_version_architectural_highlights_order_idx" ON "_landmarks_v_version_architectural_highlights" USING btree ("_order");
  CREATE INDEX "_landmarks_v_version_architectural_highlights_parent_id_idx" ON "_landmarks_v_version_architectural_highlights" USING btree ("_parent_id");
  CREATE INDEX "_landmarks_v_version_era_layers_order_idx" ON "_landmarks_v_version_era_layers" USING btree ("_order");
  CREATE INDEX "_landmarks_v_version_era_layers_parent_id_idx" ON "_landmarks_v_version_era_layers" USING btree ("_parent_id");
  CREATE INDEX "_landmarks_v_parent_idx" ON "_landmarks_v" USING btree ("parent_id");
  CREATE INDEX "_landmarks_v_version_version_landmark_id_idx" ON "_landmarks_v" USING btree ("version_landmark_id");
  CREATE INDEX "_landmarks_v_version_version_cover_image_idx" ON "_landmarks_v" USING btree ("version_cover_image_id");
  CREATE INDEX "_landmarks_v_version_version_updated_at_idx" ON "_landmarks_v" USING btree ("version_updated_at");
  CREATE INDEX "_landmarks_v_version_version_created_at_idx" ON "_landmarks_v" USING btree ("version_created_at");
  CREATE INDEX "_landmarks_v_version_version__status_idx" ON "_landmarks_v" USING btree ("version__status");
  CREATE INDEX "_landmarks_v_created_at_idx" ON "_landmarks_v" USING btree ("created_at");
  CREATE INDEX "_landmarks_v_updated_at_idx" ON "_landmarks_v" USING btree ("updated_at");
  CREATE INDEX "_landmarks_v_latest_idx" ON "_landmarks_v" USING btree ("latest");
  CREATE INDEX "media_updated_at_idx" ON "media" USING btree ("updated_at");
  CREATE INDEX "media_created_at_idx" ON "media" USING btree ("created_at");
  CREATE UNIQUE INDEX "media_filename_idx" ON "media" USING btree ("filename");
  CREATE INDEX "users_sessions_order_idx" ON "users_sessions" USING btree ("_order");
  CREATE INDEX "users_sessions_parent_id_idx" ON "users_sessions" USING btree ("_parent_id");
  CREATE INDEX "users_updated_at_idx" ON "users" USING btree ("updated_at");
  CREATE INDEX "users_created_at_idx" ON "users" USING btree ("created_at");
  CREATE UNIQUE INDEX "users_email_idx" ON "users" USING btree ("email");
  CREATE UNIQUE INDEX "payload_kv_key_idx" ON "payload_kv" USING btree ("key");
  CREATE INDEX "payload_locked_documents_global_slug_idx" ON "payload_locked_documents" USING btree ("global_slug");
  CREATE INDEX "payload_locked_documents_updated_at_idx" ON "payload_locked_documents" USING btree ("updated_at");
  CREATE INDEX "payload_locked_documents_created_at_idx" ON "payload_locked_documents" USING btree ("created_at");
  CREATE INDEX "payload_locked_documents_rels_order_idx" ON "payload_locked_documents_rels" USING btree ("order");
  CREATE INDEX "payload_locked_documents_rels_parent_idx" ON "payload_locked_documents_rels" USING btree ("parent_id");
  CREATE INDEX "payload_locked_documents_rels_path_idx" ON "payload_locked_documents_rels" USING btree ("path");
  CREATE INDEX "payload_locked_documents_rels_landmarks_id_idx" ON "payload_locked_documents_rels" USING btree ("landmarks_id");
  CREATE INDEX "payload_locked_documents_rels_media_id_idx" ON "payload_locked_documents_rels" USING btree ("media_id");
  CREATE INDEX "payload_locked_documents_rels_users_id_idx" ON "payload_locked_documents_rels" USING btree ("users_id");
  CREATE INDEX "payload_preferences_key_idx" ON "payload_preferences" USING btree ("key");
  CREATE INDEX "payload_preferences_updated_at_idx" ON "payload_preferences" USING btree ("updated_at");
  CREATE INDEX "payload_preferences_created_at_idx" ON "payload_preferences" USING btree ("created_at");
  CREATE INDEX "payload_preferences_rels_order_idx" ON "payload_preferences_rels" USING btree ("order");
  CREATE INDEX "payload_preferences_rels_parent_idx" ON "payload_preferences_rels" USING btree ("parent_id");
  CREATE INDEX "payload_preferences_rels_path_idx" ON "payload_preferences_rels" USING btree ("path");
  CREATE INDEX "payload_preferences_rels_users_id_idx" ON "payload_preferences_rels" USING btree ("users_id");
  CREATE INDEX "payload_migrations_updated_at_idx" ON "payload_migrations" USING btree ("updated_at");
  CREATE INDEX "payload_migrations_created_at_idx" ON "payload_migrations" USING btree ("created_at");`)
}

export async function down({ db, payload, req }: MigrateDownArgs): Promise<void> {
  await db.execute(sql`
   DROP TABLE "landmarks_architectural_highlights" CASCADE;
  DROP TABLE "landmarks_era_layers" CASCADE;
  DROP TABLE "landmarks" CASCADE;
  DROP TABLE "_landmarks_v_version_architectural_highlights" CASCADE;
  DROP TABLE "_landmarks_v_version_era_layers" CASCADE;
  DROP TABLE "_landmarks_v" CASCADE;
  DROP TABLE "media" CASCADE;
  DROP TABLE "users_sessions" CASCADE;
  DROP TABLE "users" CASCADE;
  DROP TABLE "payload_kv" CASCADE;
  DROP TABLE "payload_locked_documents" CASCADE;
  DROP TABLE "payload_locked_documents_rels" CASCADE;
  DROP TABLE "payload_preferences" CASCADE;
  DROP TABLE "payload_preferences_rels" CASCADE;
  DROP TABLE "payload_migrations" CASCADE;
  DROP TYPE "public"."enum_landmarks_era_layers_era";
  DROP TYPE "public"."enum_landmarks_era";
  DROP TYPE "public"."enum_landmarks_category";
  DROP TYPE "public"."enum_landmarks_continent";
  DROP TYPE "public"."enum_landmarks_status";
  DROP TYPE "public"."enum__landmarks_v_version_era_layers_era";
  DROP TYPE "public"."enum__landmarks_v_version_era";
  DROP TYPE "public"."enum__landmarks_v_version_category";
  DROP TYPE "public"."enum__landmarks_v_version_continent";
  DROP TYPE "public"."enum__landmarks_v_version_status";
  DROP TYPE "public"."enum_users_role";`)
}
