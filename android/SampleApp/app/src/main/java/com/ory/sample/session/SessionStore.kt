package com.ory.sample.session

interface SessionStore {
    fun save(token: String)
    fun load(): String?
    fun clear()
}
