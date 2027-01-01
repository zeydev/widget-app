// Lets a person leave Sill while a widget is made. The build goes on without
// the phone, and its outcome waits in `kept_builds`. The phone reads it
// straight from the database, so coming back costs no function call.

import type { SupabaseClient } from "npm:@supabase/supabase-js@2";
import type { KeptEvent } from "../../../ai/kept-events.ts";

export type KeptBuildStore = {
  /**
   * Writes what there is so far. `seconds` is how long the phone should keep
   * waiting for more, 0 once the build is over. False when the person stopped it.
   */
  save(userId: string, buildId: string, events: KeptEvent[], seconds: number): Promise<boolean>;
  stopped(userId: string, buildId: string): Promise<boolean>;
};

export function createKeptBuildStore(admin: SupabaseClient): KeptBuildStore {
  return {
    async save(userId, buildId, events, seconds) {
      const { data, error } = await admin.rpc("keep_build", {
        p_user: userId, p_build: buildId, p_events: events, p_seconds: seconds,
      });
      if (error) throw new Error("build save failed");
      return data === true;
    },
    async stopped(userId, buildId) {
      const { data, error } = await admin.from("kept_builds").select("stopped")
        .eq("user_id", userId).eq("build_id", buildId).maybeSingle();
      if (error) throw new Error("build read failed");
      return data?.stopped === true;
    },
  };
}
