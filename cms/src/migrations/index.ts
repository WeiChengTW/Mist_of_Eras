import * as migration_20261212_070906_initial from './20261212_070906_initial';
import * as migration_20261212_073647_submissions from './20261212_073647_submissions';
import * as migration_20261212_074327_contributors from './20261212_074327_contributors';

export const migrations = [
  {
    up: migration_20261212_070906_initial.up,
    down: migration_20261212_070906_initial.down,
    name: '20261212_070906_initial',
  },
  {
    up: migration_20261212_073647_submissions.up,
    down: migration_20261212_073647_submissions.down,
    name: '20261212_073647_submissions',
  },
  {
    up: migration_20261212_074327_contributors.up,
    down: migration_20261212_074327_contributors.down,
    name: '20261212_074327_contributors'
  },
];
