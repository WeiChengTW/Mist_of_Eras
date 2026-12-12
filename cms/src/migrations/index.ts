import * as migration_20261212_070906_initial from './20261212_070906_initial';

export const migrations = [
  {
    up: migration_20261212_070906_initial.up,
    down: migration_20261212_070906_initial.down,
    name: '20261212_070906_initial'
  },
];
