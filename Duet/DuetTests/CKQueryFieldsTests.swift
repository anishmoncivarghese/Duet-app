// Duet/DuetTests/CKQueryFieldsTests.swift
@testable import Duet
import Foundation
import Testing

struct CKQueryFieldsTests {
    @Test func parsesStringFromCKEnvelope() {
        let userInfo: [AnyHashable: Any] = [
            "ck": ["qry": ["rec": ["fields": [
                "senderDisplayName": ["value": "Aanya", "type": "STRING"],
                "ciphertext": ["value": Data([0x01, 0x02]).base64EncodedString(), "type": "BYTES"]
            ]]]]
        ]
        let fields = CKQueryFields(userInfo: userInfo)
        #expect(fields.string("senderDisplayName") == "Aanya")
        #expect(fields.bytes("ciphertext") == Data([0x01, 0x02]))
    }

    @Test func returnsNilForMissingKeys() {
        let fields = CKQueryFields(userInfo: [:])
        #expect(fields.string("anything") == nil)
        #expect(fields.bytes("anything") == nil)
    }
}
