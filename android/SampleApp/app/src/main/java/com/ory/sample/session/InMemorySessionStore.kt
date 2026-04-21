package com.ory.sample.session

import java.util.concurrent.locks.ReentrantLock
import kotlin.concurrent.withLock

class InMemorySessionStore(initial: String? = null) : SessionStore {
    private val lock = ReentrantLock()
    private var token: String? = initial
    override fun save(token: String) { lock.withLock { this.token = token } }
    override fun load(): String? = lock.withLock { token }
    override fun clear() { lock.withLock { token = null } }
}
