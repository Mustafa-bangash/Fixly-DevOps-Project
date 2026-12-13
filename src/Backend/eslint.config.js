import globals from 'globals';

// Correctness baseline for the existing Node backend; generated Prisma code is excluded.
export default [
  { ignores: ['node_modules/**', 'src/generated/**', 'coverage/**'] },
  {
    files: ['**/*.js'],
    languageOptions: { ecmaVersion: 'latest', sourceType: 'module', globals: globals.node },
    rules: {
      'no-undef': 'error',
      'no-dupe-args': 'error',
      'no-dupe-keys': 'error',
      'no-dupe-class-members': 'error',
      'no-unreachable': 'error',
      'no-invalid-regexp': 'error',
      'no-unsafe-finally': 'error',
      'no-unsafe-negation': 'error',
      'constructor-super': 'error',
      'no-this-before-super': 'error',
      'valid-typeof': 'error',
      'use-isnan': 'error',
    },
  },
];
