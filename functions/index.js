'use strict';

const { randomBytes, scryptSync, timingSafeEqual } = require('node:crypto');
const { initializeApp } = require('firebase-admin/app');
const { getAuth } = require('firebase-admin/auth');
const { getFirestore, FieldValue } = require('firebase-admin/firestore');
const { onRequest } = require('firebase-functions/v2/https');

initializeApp();
const db = getFirestore();
const roles = new Set(['samuel', 'rochy']);
const validCode = value => typeof value === 'string' && value.trim().length > 0 &&
  Buffer.byteLength(value, 'utf8') <= 256;
const digest = (code, salt) => scryptSync(code, Buffer.from(salt, 'hex'), 32);
const retryWindowMs = 5 * 60 * 1000;

exports.rochyAccess = onRequest({
  region: 'us-central1',
  maxInstances: 2,
  timeoutSeconds: 30,
  cors: [/^https:\/\/rochy-172d1\.(web\.app|firebaseapp\.com)$/],
}, async (request, response) => {
  response.set('Cache-Control', 'no-store');
  if (request.method !== 'POST') return response.sendStatus(405);
  try {
    const bearer = request.get('authorization');
    if (!bearer?.startsWith('Bearer ')) return response.sendStatus(401);
    let uid;
    try {
      ({ uid } = await getAuth().verifyIdToken(bearer.slice(7)));
    } catch {
      return response.sendStatus(401);
    }
    const { action, role, code, legacyCode, deviceId } = request.body || {};
    const device = db.collection('profileDevices').doc(uid);
    if (action === 'link') {
      if (!roles.has(role) || !validCode(code)) return response.sendStatus(400);
      const access = db.collection('profileAccess').doc(role);
      const throttle = db.collection('linkThrottle').doc(role);
      const status = await db.runTransaction(async transaction => {
        const [binding, record, limits] = await transaction.getAll(device, access, throttle);
        if (binding.exists) return binding.get('profileId') === role ? 200 : 403;
        if (!record.get('salt')) return 404;
        const now = Date.now();
        const windowStart = limits.get('start') ?? 0;
        const sameWindow = now - windowStart < retryWindowMs;
        const failures = sameWindow ? (limits.get('failures') ?? 0) : 0;
        if (failures >= 5) return 429;
        const actual = digest(code.trim(), record.get('salt'));
        const expected = Buffer.from(record.get('hash'), 'hex');
        if (!timingSafeEqual(actual, expected)) {
          transaction.set(throttle, { start: sameWindow ? windowStart : now, failures: failures + 1 });
          return 403;
        }
        transaction.create(device, { profileId: role, linkedAt: FieldValue.serverTimestamp() });
        transaction.delete(throttle);
        return 200;
      });
      return response.status(status).json({ linked: status === 200 });
    }

    const bound = await device.get();
    const profileId = bound.get('profileId');
    if (!roles.has(profileId)) return response.sendStatus(403);
    const access = db.collection('profileAccess').doc(profileId);
    if (action === 'changeCode') {
      if (!validCode(code)) return response.sendStatus(400);
      const salt = randomBytes(16).toString('hex');
      const hash = digest(code.trim(), salt).toString('hex');
      await db.runTransaction(async transaction => {
        const [current, activeDevice] = await transaction.getAll(access, device);
        if (activeDevice.get('profileId') !== profileId) throw Error('device_revoked');
        const previous = current.get('code');
        if (typeof previous === 'string' && /^[a-zA-Z0-9_-]{12,128}$/.test(previous)) {
          transaction.delete(db.collection('recoveryKeys').doc(previous));
        }
        transaction.set(access, { salt, hash, updatedAt: FieldValue.serverTimestamp() });
        transaction.delete(db.collection('linkThrottle').doc(profileId));
      });
      return response.json({ changed: true });
    }
    if (action === 'status') {
      const record = await access.get();
      return response.json({ customCode: !!record.get('salt') });
    }
    const allDevices = db.collection('profileDevices').where('profileId', '==', profileId);
    if (action === 'devices') {
      const devices = (await allDevices.get()).docs.map(doc => ({
        id: doc.id, current: doc.id === uid,
        linkedAt: doc.get('linkedAt')?.toDate().toISOString() ?? doc.createTime?.toDate().toISOString() ?? null,
      }));
      return response.json({ devices });
    }
    if (action === 'revoke' && (deviceId === '*' || /^[a-zA-Z0-9_-]{1,128}$/.test(deviceId ?? ''))) {
      await db.runTransaction(async transaction => {
        const activeDevice = await transaction.get(device);
        if (activeDevice.get('profileId') !== profileId) throw Error('device_revoked');
        const matches = deviceId === '*' ? (await transaction.get(allDevices)).docs :
          [await transaction.get(db.collection('profileDevices').doc(deviceId))];
        for (const match of matches) {
          if (match.id !== uid && match.get('profileId') === profileId) transaction.delete(match.ref);
        }
      });
      return response.json({ revoked: true });
    }
    return response.sendStatus(400);
  } catch (error) {
    if (error.message === 'device_revoked') return response.sendStatus(403);
    console.error('Rochy access operation failed', error.code ?? 'internal');
    return response.sendStatus(500);
  }
});
