package com.ory.sample

import com.ory.sample.flows.RawNonce
import org.junit.Assert.*
import org.junit.Test

class NonceTests {
    @Test fun generate_returnsRawAndSha256Hex() {
        val nonce = RawNonce.generate()
        assertEquals(36, nonce.raw.length)
        assertEquals(64, nonce.sha256Hex.length)
        assertTrue(nonce.sha256Hex.all { it in "0123456789abcdef" })
    }

    @Test fun sha256Hex_isStableForKnownInput() {
        // sha256("hello") = "2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824"
        val nonce = RawNonce(raw = "hello")
        assertEquals(
            "2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824",
            nonce.sha256Hex
        )
    }

    @Test fun generate_returnsDistinctValuesEachCall() {
        assertNotEquals(RawNonce.generate().raw, RawNonce.generate().raw)
    }
}
