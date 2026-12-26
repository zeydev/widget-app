import { analyticsDeletionID } from './analytics.ts';

Deno.test('analytics deletion accepts only Sill opaque IDs, never account IDs', () => {
  const uuid = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
  if (analyticsDeletionID('sill_' + uuid) !== 'sill_' + uuid) throw new Error('expected valid ID');
  for (const id of [uuid, null, undefined, 'sill_', 'sill_' + uuid + '/other', ['sill_' + uuid]]) {
    if (analyticsDeletionID(id) !== null) throw new Error('invalid deletion target');
  }
});
