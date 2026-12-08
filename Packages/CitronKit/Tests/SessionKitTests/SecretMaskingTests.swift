import Testing
@testable import SessionKit

@Suite struct SecretMaskingTests {
    @Test func nickServIdentify() {
        #expect(SecretMasking.masked(target: "NickServ", text: "IDENTIFY hunter2") == "IDENTIFY ••••••")
        #expect(SecretMasking.masked(target: "NickServ", text: "identify alice hunter2") == "identify alice ••••••")
    }

    @Test func nickServRegisterKeepsEmail() {
        #expect(SecretMasking.masked(target: "nickserv", text: "REGISTER hunter2 alice@example.com") == "REGISTER •••••• alice@example.com")
    }

    @Test func ghostAndSetPassword() {
        #expect(SecretMasking.masked(target: "NickServ", text: "GHOST alice hunter2") == "GHOST alice ••••••")
        #expect(SecretMasking.masked(target: "NickServ", text: "SET PASSWORD hunter2") == "SET PASSWORD ••••••")
    }

    @Test func chanServ() {
        #expect(SecretMasking.masked(target: "ChanServ", text: "IDENTIFY #citron hunter2") == "IDENTIFY #citron ••••••")
        #expect(SecretMasking.masked(target: "ChanServ", text: "REGISTER #citron A channel") == "REGISTER #citron A channel")
        #expect(SecretMasking.masked(target: "ChanServ", text: "SET #citron PASSWORD hunter2") == "SET #citron PASSWORD ••••••")
    }

    @Test func otherCommandsAndTargetsUnchanged() {
        #expect(SecretMasking.masked(target: "NickServ", text: "INFO alice") == "INFO alice")
        #expect(SecretMasking.masked(target: "ChanServ", text: "OP #citron") == "OP #citron")
        #expect(SecretMasking.masked(target: "alice", text: "IDENTIFY hunter2") == "IDENTIFY hunter2")
        #expect(SecretMasking.masked(target: "#citron", text: "register hunter2") == "register hunter2")
    }

    @Test func serviceWithServerSuffix() {
        #expect(SecretMasking.masked(target: "NickServ@services.libera.chat", text: "IDENTIFY hunter2") == "IDENTIFY ••••••")
    }
}
