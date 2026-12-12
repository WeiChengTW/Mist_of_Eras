import { MigrateUpArgs, MigrateDownArgs, sql } from '@payloadcms/db-postgres'

export async function up({ db, payload, req }: MigrateUpArgs): Promise<void> {
  await db.execute(sql`
   ALTER TYPE "public"."enum_submissions_kind" ADD VALUE 'newPlace' BEFORE 'reflection';
  ALTER TYPE "public"."enum_users_role" ADD VALUE 'contributor';
  CREATE TABLE "submissions_rels" (
  	"id" serial PRIMARY KEY NOT NULL,
  	"order" integer,
  	"parent_id" integer NOT NULL,
  	"path" varchar NOT NULL,
  	"media_id" integer
  );
  
  CREATE TABLE "landmarks_rels" (
  	"id" serial PRIMARY KEY NOT NULL,
  	"order" integer,
  	"parent_id" integer NOT NULL,
  	"path" varchar NOT NULL,
  	"users_id" integer
  );
  
  CREATE TABLE "_landmarks_v_rels" (
  	"id" serial PRIMARY KEY NOT NULL,
  	"order" integer,
  	"parent_id" integer NOT NULL,
  	"path" varchar NOT NULL,
  	"users_id" integer
  );
  
  ALTER TABLE "submissions" ADD COLUMN "landmark_ref" varchar;
  ALTER TABLE "submissions" ADD COLUMN "map_link" varchar;
  ALTER TABLE "submissions" ADD COLUMN "latitude" numeric;
  ALTER TABLE "submissions" ADD COLUMN "longitude" numeric;
  ALTER TABLE "submissions_rels" ADD CONSTRAINT "submissions_rels_parent_fk" FOREIGN KEY ("parent_id") REFERENCES "public"."submissions"("id") ON DELETE cascade ON UPDATE no action;
  ALTER TABLE "submissions_rels" ADD CONSTRAINT "submissions_rels_media_fk" FOREIGN KEY ("media_id") REFERENCES "public"."media"("id") ON DELETE cascade ON UPDATE no action;
  ALTER TABLE "landmarks_rels" ADD CONSTRAINT "landmarks_rels_parent_fk" FOREIGN KEY ("parent_id") REFERENCES "public"."landmarks"("id") ON DELETE cascade ON UPDATE no action;
  ALTER TABLE "landmarks_rels" ADD CONSTRAINT "landmarks_rels_users_fk" FOREIGN KEY ("users_id") REFERENCES "public"."users"("id") ON DELETE cascade ON UPDATE no action;
  ALTER TABLE "_landmarks_v_rels" ADD CONSTRAINT "_landmarks_v_rels_parent_fk" FOREIGN KEY ("parent_id") REFERENCES "public"."_landmarks_v"("id") ON DELETE cascade ON UPDATE no action;
  ALTER TABLE "_landmarks_v_rels" ADD CONSTRAINT "_landmarks_v_rels_users_fk" FOREIGN KEY ("users_id") REFERENCES "public"."users"("id") ON DELETE cascade ON UPDATE no action;
  CREATE INDEX "submissions_rels_order_idx" ON "submissions_rels" USING btree ("order");
  CREATE INDEX "submissions_rels_parent_idx" ON "submissions_rels" USING btree ("parent_id");
  CREATE INDEX "submissions_rels_path_idx" ON "submissions_rels" USING btree ("path");
  CREATE INDEX "submissions_rels_media_id_idx" ON "submissions_rels" USING btree ("media_id");
  CREATE INDEX "landmarks_rels_order_idx" ON "landmarks_rels" USING btree ("order");
  CREATE INDEX "landmarks_rels_parent_idx" ON "landmarks_rels" USING btree ("parent_id");
  CREATE INDEX "landmarks_rels_path_idx" ON "landmarks_rels" USING btree ("path");
  CREATE INDEX "landmarks_rels_users_id_idx" ON "landmarks_rels" USING btree ("users_id");
  CREATE INDEX "_landmarks_v_rels_order_idx" ON "_landmarks_v_rels" USING btree ("order");
  CREATE INDEX "_landmarks_v_rels_parent_idx" ON "_landmarks_v_rels" USING btree ("parent_id");
  CREATE INDEX "_landmarks_v_rels_path_idx" ON "_landmarks_v_rels" USING btree ("path");
  CREATE INDEX "_landmarks_v_rels_users_id_idx" ON "_landmarks_v_rels" USING btree ("users_id");`)
}

export async function down({ db, payload, req }: MigrateDownArgs): Promise<void> {
  await db.execute(sql`
   ALTER TABLE "submissions_rels" DISABLE ROW LEVEL SECURITY;
  ALTER TABLE "landmarks_rels" DISABLE ROW LEVEL SECURITY;
  ALTER TABLE "_landmarks_v_rels" DISABLE ROW LEVEL SECURITY;
  DROP TABLE "submissions_rels" CASCADE;
  DROP TABLE "landmarks_rels" CASCADE;
  DROP TABLE "_landmarks_v_rels" CASCADE;
  ALTER TABLE "submissions" ALTER COLUMN "kind" SET DATA TYPE text;
  ALTER TABLE "submissions" ALTER COLUMN "kind" SET DEFAULT 'story'::text;
  DROP TYPE "public"."enum_submissions_kind";
  CREATE TYPE "public"."enum_submissions_kind" AS ENUM('correction', 'story', 'reflection', 'easterEgg');
  ALTER TABLE "submissions" ALTER COLUMN "kind" SET DEFAULT 'story'::"public"."enum_submissions_kind";
  ALTER TABLE "submissions" ALTER COLUMN "kind" SET DATA TYPE "public"."enum_submissions_kind" USING "kind"::"public"."enum_submissions_kind";
  ALTER TABLE "users" ALTER COLUMN "role" SET DATA TYPE text;
  ALTER TABLE "users" ALTER COLUMN "role" SET DEFAULT 'editor'::text;
  DROP TYPE "public"."enum_users_role";
  CREATE TYPE "public"."enum_users_role" AS ENUM('admin', 'editor');
  ALTER TABLE "users" ALTER COLUMN "role" SET DEFAULT 'editor'::"public"."enum_users_role";
  ALTER TABLE "users" ALTER COLUMN "role" SET DATA TYPE "public"."enum_users_role" USING "role"::"public"."enum_users_role";
  ALTER TABLE "submissions" DROP COLUMN "landmark_ref";
  ALTER TABLE "submissions" DROP COLUMN "map_link";
  ALTER TABLE "submissions" DROP COLUMN "latitude";
  ALTER TABLE "submissions" DROP COLUMN "longitude";`)
}
