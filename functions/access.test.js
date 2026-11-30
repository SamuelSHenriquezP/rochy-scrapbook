'use strict';

const assert = require('node:assert/strict');
const { once } = require('node:events');
const { createServer } = require('node:http');
const { test } = require('node:test');
const { getFirestore } = require('firebase-admin/firestore');
const express = require('express');

test('profiles can choose, rotate and recover their own personal code', async () => {
  assert.ok(process.env.FIRESTORE_EMULATOR_HOST && process.env.FIREBASE_AUTH_EMULATOR_HOST,
    'Run against local Firestore and Auth emulators.');
  const { rochyAccess } = require('./index');
  const db = getFirestore();
  const app = express();
  app.use(express.json());
  app.post('/', rochyAccess);
  const server = createServer(app);
  server.listen(0, '127.0.0.1');
  await once(server, 'listening');
  const url = 'http://127.0.0.1:' + server.address().port;

  async function newDevice() {
    const response = await fetch(
      'http://' + process.env.FIREBASE_AUTH_EMULATOR_HOST +
      '/identitytoolkit.googleapis.com/v1/accounts:signUp?key=fake-key',
      { method: 'POST', body: JSON.stringify({ returnSecureToken: true }),
        headers: { 'Content-Type': 'application/json' } });
    assert.equal(response.status, 200);
    return response.json();
  }

  async function call(device, body, expected) {
    const response = await fetch(url, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json',
        ...(device ? { Authorization: 'Bearer ' + device.idToken } : {}) },
      body: JSON.stringify(body),
    });
    assert.equal(response.status, expected, body.action);
    const raw = await response.text();
    return response.headers.get('content-type')?.includes('application/json')
      ? JSON.parse(raw) : raw;
  }

  try {
    const sam = await newDevice();
    const rochy = await newDevice();
    const recovered = await newDevice();
    const probe = await newDevice();
    await db.doc('profileDevices/' + sam.localId).set({ profileId: 'samuel' });
    await db.doc('profileDevices/' + rochy.localId).set({ profileId: 'rochy' });
    await call(null, { action: 'status' }, 401);
    await call(probe, { action: 'changeCode', code: 'x' }, 403);
    await call(sam, { action: 'changeCode', code: 'ñ' }, 200);
    await call(rochy, { action: 'changeCode', code: 'Largo ! 123 ✨' }, 200);
    const saved = (await db.doc('profileAccess/samuel').get()).data();
    assert.equal(saved.hash.length, 64);
    assert.equal(saved.code, undefined);
    await call(probe, { action: 'link', role: 'rochy', code: 'ñ' }, 403);
    await call(recovered, { action: 'link', role: 'samuel', code: 'ñ' }, 200);
    const listed = await call(sam, { action: 'devices' }, 200);
    assert.deepEqual(new Set(listed.devices.map(device => device.id)),
      new Set([sam.localId, recovered.localId]));
    await call(sam, { action: 'revoke', deviceId: '*' }, 200);
    await call(recovered, { action: 'status' }, 403);
    await call(sam, { action: 'changeCode', code: 'Sam nuevo!' }, 200);
    for (let i = 0; i < 5; i++) {
      await call(probe, { action: 'link', role: 'samuel', code: 'ñ' }, 403);
    }
    await call(recovered, { action: 'link', role: 'samuel', code: 'Sam nuevo!' }, 429);
    await db.doc('linkThrottle/samuel').update({ start: Date.now() - 310000 });
    await call(recovered, { action: 'link', role: 'samuel', code: 'Sam nuevo!' }, 200);
    await call(probe, { action: 'link', role: 'rochy', code: 'Largo ! 123 ✨' }, 200);
  } finally {
    server.close();
    await db.terminate();
  }
});
