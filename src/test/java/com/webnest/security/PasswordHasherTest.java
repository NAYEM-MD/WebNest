package com.webnest.security;

import org.junit.jupiter.api.Test;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

class PasswordHasherTest {

    @Test
    void hashIsNotPlaintextAndDiffersAcrossSalts() {
        String first = PasswordHasher.hash("correct horse battery staple");
        String second = PasswordHasher.hash("correct horse battery staple");

        assertNotEquals("correct horse battery staple", first);
        assertNotEquals(first, second);
        assertTrue(first.startsWith("$2a$"));
    }

    @Test
    void verifyAcceptsCorrectPassword() {
        String hash = PasswordHasher.hash("s3cret-password");

        assertTrue(PasswordHasher.verify("s3cret-password", hash));
    }

    @Test
    void verifyRejectsWrongPassword() {
        String hash = PasswordHasher.hash("s3cret-password");

        assertFalse(PasswordHasher.verify("wrong-password", hash));
    }

    @Test
    void hashRejectsNullAndBlankPasswords() {
        assertThrows(IllegalArgumentException.class, () -> PasswordHasher.hash(null));
        assertThrows(IllegalArgumentException.class, () -> PasswordHasher.hash(""));
        assertThrows(IllegalArgumentException.class, () -> PasswordHasher.hash("   "));
    }

    @Test
    void verifyFailsSafelyOnNullBlankAndMalformedInput() {
        String hash = PasswordHasher.hash("s3cret-password");

        assertFalse(PasswordHasher.verify(null, hash));
        assertFalse(PasswordHasher.verify("", hash));
        assertFalse(PasswordHasher.verify("s3cret-password", null));
        assertFalse(PasswordHasher.verify("s3cret-password", ""));
        assertFalse(PasswordHasher.verify("s3cret-password", "not-a-bcrypt-hash"));
        assertFalse(PasswordHasher.verify(
                "s3cret-password", "pbkdf2$210000$REPLACE_WITH_REAL_SALT$REPLACE_WITH_REAL_HASH"));
    }

    @Test
    void costFactorIsSensible() {
        assertEquals(12, PasswordHasher.COST);
    }
}
