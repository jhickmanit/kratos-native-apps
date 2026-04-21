package com.ory.sample

import androidx.test.core.app.ApplicationProvider
import androidx.test.ext.junit.runners.AndroidJUnit4
import com.ory.sample.session.InMemorySessionStore
import com.ory.sample.session.KeystoreSession
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class SessionStoreTests {
    @Test fun keystore_roundTrip() {
        val ctx = ApplicationProvider.getApplicationContext<android.content.Context>()
        val store = KeystoreSession(ctx, fileName = "ory.test.${System.nanoTime()}")
        store.clear()
        assertNull(store.load())
        store.save("abc"); assertEquals("abc", store.load())
        store.save("xyz"); assertEquals("xyz", store.load())
        store.clear(); assertNull(store.load())
    }

    @Test fun inMemory_roundTrip() {
        val s = InMemorySessionStore()
        assertNull(s.load())
        s.save("abc"); assertEquals("abc", s.load())
        s.clear(); assertNull(s.load())
    }
}
