/**
 * Short-lived server cache for the ESM New Experience (catalog and eligibility results).
 * Uses the org cache partition "EsmCache" when the org has one; otherwise it does nothing and every call is computed.
 * (esm264's 10 MB of platform cache is fully allocated to ESM's own partitions, so there it is off; BT can allocate 1 MB.)
 */
public with sharing class EsmCache {
    @TestVisible static Map<String, Object> memory = new Map<String, Object>();   // per transaction, and the store used in tests
    private static Cache.OrgPartition part() {
        try { return Cache.Org.getPartition('local.EsmCache'); } catch (Exception e) { return null; }
    }
    public static Object get(String key) {
        if (memory.containsKey(key)) return memory.get(key);
        Cache.OrgPartition p = part();
        if (p == null) return null;
        try { return p.get(key); } catch (Exception e) { return null; }
    }
    public static void put(String key, Object value, Integer ttlSeconds) {
        memory.put(key, value);
        Cache.OrgPartition p = part();
        if (p == null) return;
        try { p.put(key, value, Math.max(300, ttlSeconds)); } catch (Exception e) { /* cache full or not allocated: compute next time */ }
    }
}
