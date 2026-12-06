/// <reference types="bun" />

import { describe, expect, mock, test } from 'bun:test';

mock.module('react-native', () => ({
  I18nManager: { isRTL: false, doLeftAndRightSwapInRTL: true },
  Platform: { OS: 'ios' },
  processColor: (color: unknown) => color,
  StyleSheet: { flatten: (style: unknown) => style },
}));

const { validateBackgroundScale } = await import('../bottomSheetUtils');

describe('scaleBackground', () => {
  test.each([undefined, false, true])(
    'accepts the boolean option %p',
    (value) => {
      expect(() => validateBackgroundScale(value)).not.toThrow();
    }
  );

  test.each([0.01, 0.85, 0.92, 0.999, 1])(
    'accepts the custom scale %p',
    (value) => {
      expect(() => validateBackgroundScale(value)).not.toThrow();
    }
  );

  test.each([0, -0.5, 1.001, NaN, Infinity, -Infinity])(
    'rejects the invalid scale %p',
    (value) => {
      expect(() => validateBackgroundScale(value)).toThrow(
        'scaleBackground must be greater than 0 and at most 1.'
      );
    }
  );
});
