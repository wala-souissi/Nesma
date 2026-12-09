// Security rules tests (Firestore emulator only — never the real database).
//
//   cd firebase/tests && npm install && npm test
//
import { readFileSync } from 'node:fs';
import { after, before, beforeEach, describe, test } from 'node:test';
import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import {
  Timestamp,
  deleteDoc,
  doc,
  getDoc,
  getDocs,
  collection,
  query,
  serverTimestamp,
  setDoc,
  updateDoc,
  where,
  writeBatch,
} from 'firebase/firestore';

const DAY = 24 * 3600 * 1000;
let env;

const farmerProfile = {
  uid: 'salma',
  role: 'farmer',
  email: 'salma@test.tn',
  firstName: 'سلمى',
  lastName: 'بن علي',
  phoneNumber: '+216 22 345 678',
  address: 'طريق قربة، نابل',
  selectedProducts: ['بطاطا', 'طماطم', 'فلفل'],
  cartId: 'NESMA-CART-0150',
};

const db = (uid, email) => env.authenticatedContext(uid, { email }).firestore();
const salma = () => db('salma', 'salma@test.tn');
const karima = () => db('karima', 'karima@test.tn');
const mounir = () => db('mounir', 'mounir@test.tn');

function validLabel(overrides = {}) {
  return {
    labelId: 'salma_s1',
    farmerId: 'salma',
    farmerName: 'سلمى بن علي',
    farmerPhone: '+216 22 345 678',
    farmerAddress: 'طريق قربة، نابل',
    products: [{ productName: 'طماطم', quantity: 25, unit: 'kg' }],
    harvestedAt: Timestamp.fromMillis(Date.now() - 3600 * 1000),
    publishedAt: serverTimestamp(),
    expiresAt: Timestamp.fromMillis(Date.now() + 7 * DAY),
    cartId: 'NESMA-CART-0150',
    sessionId: 's1',
    ...overrides,
  };
}

function validHarvest(id = 'salma_s1_0', overrides = {}) {
  return {
    harvestId: id,
    farmerId: 'salma',
    productName: 'طماطم',
    quantity: 12.5,
    unit: 'kg',
    harvestedAt: Timestamp.fromMillis(Date.now() - 60000),
    cartId: 'NESMA-CART-0150',
    sessionId: 's1',
    createdAt: serverTimestamp(),
    ...overrides,
  };
}

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'nesma-82ffd',
    firestore: {
      rules: readFileSync(new URL('../../firestore.rules', import.meta.url), 'utf8'),
      host: '127.0.0.1',
      port: 8080,
    },
  });
});

after(async () => env?.cleanup());

beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (ctx) => {
    const fs = ctx.firestore();
    const t = Timestamp.now();
    await setDoc(doc(fs, 'users/salma'), {
      ...farmerProfile, createdAt: t, updatedAt: t, configurationUpdatedAt: t,
    });
    await setDoc(doc(fs, 'users/karima'), {
      uid: 'karima', role: 'buyer', email: 'karima@test.tn', firstName: 'كريمة',
      lastName: 'حداد', phoneNumber: '+216 71 555 019', address: '', createdAt: t, updatedAt: t,
    });
    await setDoc(doc(fs, 'users/mounir'), {
      uid: 'mounir', role: 'farmer', email: 'mounir@test.tn', firstName: '', lastName: '',
      phoneNumber: '', address: '', selectedProducts: [], cartId: null,
      configurationUpdatedAt: null, createdAt: t, updatedAt: t,
    });
    await setDoc(doc(fs, 'carts/NESMA-CART-0150'), { cartId: 'NESMA-CART-0150', ownerId: 'salma' });
    await setDoc(doc(fs, 'carts/NESMA-CART-0151'), { cartId: 'NESMA-CART-0151', ownerId: null });
  });
});

describe('users', () => {
  const newBuyer = (overrides = {}) => ({
    uid: 'nadia', role: 'buyer', email: 'nadia@test.tn', firstName: 'نادية', lastName: 'ق',
    phoneNumber: '+216 50 111 222', address: '',
    createdAt: serverTimestamp(), updatedAt: serverTimestamp(), ...overrides,
  });

  test('a user creates her own profile', async () => {
    await assertSucceeds(setDoc(doc(db('nadia', 'nadia@test.tn'), 'users/nadia'), newBuyer()));
  });

  test('cannot create a profile with an invented role', async () => {
    await assertFails(setDoc(doc(db('nadia', 'nadia@test.tn'), 'users/nadia'), newBuyer({ role: 'admin' })));
  });

  test('cannot create someone else\'s profile', async () => {
    await assertFails(setDoc(doc(db('nadia', 'nadia@test.tn'), 'users/other'), newBuyer({ uid: 'other' })));
  });

  test('profiles are private', async () => {
    await assertSucceeds(getDoc(doc(salma(), 'users/salma')));
    await assertFails(getDoc(doc(karima(), 'users/salma')));
  });

  test('role cannot be changed', async () => {
    await assertFails(updateDoc(doc(karima(), 'users/karima'), { role: 'farmer', updatedAt: serverTimestamp() }));
  });

  test('farmer onboarding: claim a free cart + profile in one batch', async () => {
    const fs = mounir();
    const b = writeBatch(fs);
    b.update(doc(fs, 'users/mounir'), {
      firstName: 'منير', lastName: 'ب', phoneNumber: '+216 98 000 111', address: 'باجة',
      selectedProducts: ['تمر', 'زيتون', 'بصل'], cartId: 'NESMA-CART-0151',
      updatedAt: serverTimestamp(), configurationUpdatedAt: serverTimestamp(),
    });
    b.update(doc(fs, 'carts/NESMA-CART-0151'), { ownerId: 'mounir', linkedAt: serverTimestamp() });
    await assertSucceeds(b.commit());
  });

  test('cannot link a cart without claiming it', async () => {
    await assertFails(updateDoc(doc(mounir(), 'users/mounir'), {
      firstName: 'منير', lastName: 'ب', phoneNumber: '+216 98 000 111', address: 'باجة',
      selectedProducts: ['تمر', 'زيتون', 'بصل'], cartId: 'NESMA-CART-0151',
      updatedAt: serverTimestamp(), configurationUpdatedAt: serverTimestamp(),
    }));
  });

  test('exactly three seasonal products', async () => {
    await assertFails(updateDoc(doc(salma(), 'users/salma'), {
      selectedProducts: ['تمر', 'زيتون'], updatedAt: serverTimestamp(),
      configurationUpdatedAt: serverTimestamp(),
    }));
    await assertSucceeds(updateDoc(doc(salma(), 'users/salma'), {
      selectedProducts: ['تمر', 'زيتون', 'فراولة'], updatedAt: serverTimestamp(),
      configurationUpdatedAt: serverTimestamp(),
    }));
  });

  test('server clock ping only touches lastSeenAt', async () => {
    await assertSucceeds(updateDoc(doc(salma(), 'users/salma'), { lastSeenAt: serverTimestamp() }));
  });
});

describe('carts', () => {
  test('a farmer cannot take a cart owned by another farmer', async () => {
    await assertFails(updateDoc(doc(mounir(), 'carts/NESMA-CART-0150'), {
      ownerId: 'mounir', linkedAt: serverTimestamp(),
    }));
  });

  test('a buyer cannot claim a cart', async () => {
    await assertFails(updateDoc(doc(karima(), 'carts/NESMA-CART-0151'), {
      ownerId: 'karima', linkedAt: serverTimestamp(),
    }));
  });

  test('a cart registered without an ownerId field can be claimed', async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), 'carts/NESMA-CART-0152'), { cartId: 'NESMA-CART-0152' });
    });
    const fs = mounir();
    const b = writeBatch(fs);
    b.update(doc(fs, 'users/mounir'), {
      firstName: 'منير', lastName: 'ب', phoneNumber: '+216 98 000 111', address: 'باجة',
      selectedProducts: ['تمر', 'زيتون', 'بصل'], cartId: 'NESMA-CART-0152',
      updatedAt: serverTimestamp(), configurationUpdatedAt: serverTimestamp(),
    });
    b.update(doc(fs, 'carts/NESMA-CART-0152'), { ownerId: 'mounir', linkedAt: serverTimestamp() });
    await assertSucceeds(b.commit());
  });

  test('carts are registered only by the admin', async () => {
    await assertFails(setDoc(doc(salma(), 'carts/NESMA-CART-0999'), { cartId: 'NESMA-CART-0999', ownerId: null }));
  });
});

describe('harvests', () => {
  test('a farmer writes and reads her own records', async () => {
    await assertSucceeds(setDoc(doc(salma(), 'harvests/salma_s1_0'), validHarvest()));
    await assertSucceeds(getDocs(query(collection(salma(), 'harvests'), where('farmerId', '==', 'salma'))));
  });

  test('re-sending the same record is allowed (idempotent)', async () => {
    const record = validHarvest(); // same cart RTC time both times
    await setDoc(doc(salma(), 'harvests/salma_s1_0'), record);
    await assertSucceeds(setDoc(doc(salma(), 'harvests/salma_s1_0'), record));
  });

  test('re-sending cannot change a recorded weight', async () => {
    const record = validHarvest();
    await setDoc(doc(salma(), 'harvests/salma_s1_0'), record);
    await assertFails(setDoc(doc(salma(), 'harvests/salma_s1_0'), { ...record, quantity: 99 }));
  });

  test('history is private', async () => {
    await setDoc(doc(salma(), 'harvests/salma_s1_0'), validHarvest());
    await assertFails(getDoc(doc(karima(), 'harvests/salma_s1_0')));
    await assertFails(getDocs(query(collection(mounir(), 'harvests'), where('farmerId', '==', 'salma'))));
  });

  test('invalid quantity is rejected', async () => {
    await assertFails(setDoc(doc(salma(), 'harvests/salma_s1_0'), validHarvest('salma_s1_0', { quantity: -3 })));
  });

  test('a farmer cannot write records for another farmer', async () => {
    await assertFails(setDoc(doc(mounir(), 'harvests/salma_s9_0'), validHarvest('salma_s9_0')));
  });
});

describe('labels', () => {
  test('a farmer publishes; buyers can read; signed-out users cannot', async () => {
    await assertSucceeds(setDoc(doc(salma(), 'labels/salma_s1'), validLabel()));
    await assertSucceeds(getDoc(doc(karima(), 'labels/salma_s1')));
    await assertFails(getDoc(doc(env.unauthenticatedContext().firestore(), 'labels/salma_s1')));
  });

  test('validity must be exactly 7 days', async () => {
    await assertFails(setDoc(doc(salma(), 'labels/salma_s1'),
      validLabel({ expiresAt: Timestamp.fromMillis(Date.now() + 8 * DAY) })));
    await assertFails(setDoc(doc(salma(), 'labels/salma_s1'),
      validLabel({ expiresAt: Timestamp.fromMillis(Date.now() + 1 * DAY) })));
  });

  test('publication time comes from the server', async () => {
    await assertFails(setDoc(doc(salma(), 'labels/salma_s1'),
      validLabel({ publishedAt: Timestamp.fromMillis(Date.now()) })));
  });

  test('a farmer cannot publish under another identity', async () => {
    await assertFails(setDoc(doc(salma(), 'labels/salma_s1'), validLabel({ farmerPhone: '+216 99 999 999' })));
    await assertFails(setDoc(doc(mounir(), 'labels/salma_s1'), validLabel()));
  });

  test('buyers cannot publish', async () => {
    await assertFails(setDoc(doc(karima(), 'labels/karima_s1'),
      validLabel({ labelId: 'karima_s1', farmerId: 'karima' })));
  });

  test('one label per session, never modified', async () => {
    await setDoc(doc(salma(), 'labels/salma_s1'), validLabel());
    await assertFails(setDoc(doc(salma(), 'labels/salma_s1'), validLabel()));
    await assertFails(updateDoc(doc(salma(), 'labels/salma_s1'), { products: [] }));
  });

  test('label ID must match the session', async () => {
    await assertFails(setDoc(doc(salma(), 'labels/salma_other'), validLabel({ labelId: 'salma_other' })));
  });

  test('an active label cannot be deleted, even by its owner', async () => {
    await setDoc(doc(salma(), 'labels/salma_s1'), validLabel());
    await assertFails(deleteDoc(doc(salma(), 'labels/salma_s1')));
  });

  test('an expired label is deleted only by its owner', async () => {
    // Seed a label that expired an hour ago (bypassing creation rules).
    await env.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), 'labels/salma_old'), {
        ...validLabel({ labelId: 'salma_old', sessionId: 'old' }),
        publishedAt: Timestamp.fromMillis(Date.now() - 7 * DAY - 3600e3),
        expiresAt: Timestamp.fromMillis(Date.now() - 3600e3),
      });
    });
    await assertFails(deleteDoc(doc(karima(), 'labels/salma_old')));
    await assertFails(deleteDoc(doc(mounir(), 'labels/salma_old')));
    await assertSucceeds(deleteDoc(doc(salma(), 'labels/salma_old')));
  });
});
