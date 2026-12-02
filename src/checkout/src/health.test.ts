import { strict as assert } from 'node:assert';
import { test } from 'node:test';
import { ConfigService } from '@nestjs/config';
import { AppController } from './app.controller';

test('health responde ok', () => {
  const controller = new AppController(new ConfigService());
  assert.deepEqual(controller.health(), { status: 'ok' });
});
