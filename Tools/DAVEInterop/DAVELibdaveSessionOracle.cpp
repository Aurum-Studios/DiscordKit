// File: Tools/DAVEInterop/DAVELibdaveSessionOracle.cpp
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com

#include <dave/dave_interfaces.h>
#include <dave/logger.h>

#include <cstdio>
#include <cstdint>
#include <iostream>
#include <memory>
#include <set>
#include <sstream>
#include <stdexcept>
#include <string>
#include <string_view>
#include <utility>
#include <variant>
#include <vector>

namespace {
using Bytes = std::vector<uint8_t>;
using discord::dave::RosterMap;
constexpr size_t maxWireBytes = 1024 * 1024;
constexpr size_t maxCommands = 32;
constexpr std::string_view hexDigits = "0123456789abcdef";

/// Fails a protocol or session precondition without exposing inputs or native errors.
void require(bool valid)
{
    if (!valid) throw std::runtime_error("oracle failure");
}

/// Reads one complete command, bounding storage before accepting each byte.
/// Throws for an absent terminator or an oversized command.
std::string readLine()
{
    std::string line;
    for (int next; (next = std::cin.get()) != '\n';) {
        require(next != EOF && line.size() < 2 * maxWireBytes + 64);
        line.push_back(static_cast<char>(next));
    }
    return line;
}

/// Decodes a nonempty lower-case hexadecimal wire field within the per-message bound.
/// Throws on malformed or oversized input.
Bytes decode(std::string_view field)
{
    require(!field.empty() && field.size() % 2 == 0 && field.size() / 2 <= maxWireBytes);
    Bytes bytes;
    bytes.reserve(field.size() / 2);
    for (size_t i = 0; i < field.size(); i += 2) {
        const auto hi = hexDigits.find(field[i]);
        const auto lo = hexDigits.find(field[i + 1]);
        require(hi != std::string_view::npos && lo != std::string_view::npos);
        bytes.push_back(static_cast<uint8_t>(hi * 16 + lo));
    }
    return bytes;
}

/// Writes bounded binary data as lower-case hex to the fixture pipe.
void writeHex(const Bytes& bytes)
{
    require(!bytes.empty() && bytes.size() <= maxWireBytes);
    for (auto byte : bytes) std::cout << hexDigits[byte >> 4] << hexDigits[byte & 15];
}

/// Interprets a big-endian synthetic group identifier using libdave's numeric API.
uint64_t groupID(const Bytes& bytes)
{
    require(bytes.size() == 8);
    uint64_t value = 0;
    for (auto byte : bytes) value = (value << 8) | byte;
    return value;
}

/// Suppresses all native log text, including verbose wire descriptions and errors.
void discardLog(discord::dave::LoggingSeverity, const char*, int, const std::string&) {}

/// Owns one transient native libdave peer and the roster projected by its API.
class Oracle {
public:
    /// Creates a DAVE v1 session for a fixture member and emits its bare KeyPackage.
    void open(const Bytes& group, const Bytes& externalSender, const std::string& user)
    {
        require(!session_ && (user == "2" || user == "3" || user == "4"));
        session_ = discord::dave::mls::CreateSession(nullptr, {},
            [this](const std::string&, const std::string&) { nativeFailure_ = true; });
        require(session_ != nullptr);
        std::shared_ptr<::mlspp::SignaturePrivateKey> transientKey;
        session_->Init(1, groupID(group), user, transientKey);
        session_->SetExternalSender(externalSender);
        for (const char* recognized : {"1", "2", "3", "4"}) {
            session_->AddRecognizedUser(recognized);
        }
        const auto package = session_->GetMarshalledKeyPackage();
        require(!nativeFailure_ && !package.empty() && package.size() <= maxWireBytes);
        std::cout << "PACKAGE ";
        writeHex(package);
        std::cout << std::endl;
    }

    /// Joins the independently selected bare Welcome and initializes the native roster.
    void join(Bytes welcome)
    {
        require(session_ && !joined_);
        const auto roster = session_->ProcessWelcome(std::move(welcome));
        require(!nativeFailure_ && roster.has_value());
        applyRoster(*roster);
        joined_ = true;
    }

    /// Gives libdave the exact proposal vector and its append/revoke operation byte.
    void proposals(Bytes vector, bool revoke)
    {
        require(joined_ && vector.size() < maxWireBytes);
        vector.insert(vector.begin(), revoke ? 1 : 0);
        session_->ProcessProposals(std::move(vector));
        require(!nativeFailure_);
    }

    /// Applies a delivery-service winner through libdave and reports its native disposition.
    /// A rejected commit is observable without discarding the current peer or roster.
    void accept(Bytes commit)
    {
        require(joined_);
        auto outcome = session_->ProcessCommit(std::move(commit));
        if (const auto* roster = std::get_if<RosterMap>(&outcome)) {
            require(!nativeFailure_);
            applyRoster(*roster);
            std::cout << "OK" << std::endl;
        } else {
            nativeFailure_ = false;
            const auto failed = std::holds_alternative<discord::dave::failed_t>(outcome);
            std::cout << (failed ? "INVALID" : "IGNORED") << std::endl;
        }
    }

    /// Emits the native epoch authenticator and sorted roster IDs to the private pipe only.
    void report() const
    {
        require(joined_ && !roster_.empty());
        const auto authenticator = session_->GetLastEpochAuthenticator();
        require(authenticator.size() == 32);
        std::cout << "STATE ";
        writeHex(authenticator);
        const char* separator = " ";
        for (auto user : roster_) {
            std::cout << separator << user;
            separator = ",";
        }
        std::cout << std::endl;
    }

private:
    /// Applies libdave's roster changes, interpreting empty identity keys as removals.
    void applyRoster(const RosterMap& changes)
    {
        for (const auto& [user, identityKey] : changes) {
            if (identityKey.empty()) roster_.erase(user);
            else roster_.insert(user);
        }
    }

    bool nativeFailure_ = false;
    bool joined_ = false;
    std::set<uint64_t> roster_;
    std::unique_ptr<discord::dave::mls::ISession> session_;
};
} // namespace

/// Serves a bounded, offline fixture transcript with fixed diagnostics.
/// Returns zero on QUIT, or one after emitting a sanitized failure stage.
int main()
{
    const char* stage = "protocol";
    try {
        discord::dave::SetLogSink(discardLog);
        Oracle oracle;
        for (size_t index = 0; index < maxCommands; ++index) {
            stage = "protocol";
            std::istringstream command(readLine());
            std::string operation;
            require(static_cast<bool>(command >> operation));
            std::string field;
            std::string extra;
            if (operation == "OPEN") {
                stage = "open";
                std::string sender;
                std::string user;
                require(static_cast<bool>(command >> field >> sender >> user) && !(command >> extra));
                oracle.open(decode(field), decode(sender), user);
                continue;
            }
            if (operation == "STATE" || operation == "QUIT") {
                require(!(command >> extra));
                if (operation == "QUIT") {
                    std::cout << "OK" << std::endl;
                    return 0;
                }
                stage = "state";
                oracle.report();
                continue;
            }
            require(static_cast<bool>(command >> field) && !(command >> extra));
            auto payload = decode(field);
            if (operation == "ACCEPT") {
                stage = "commit";
                oracle.accept(std::move(payload));
                continue;
            }
            if (operation == "JOIN") {
                stage = "welcome";
                oracle.join(std::move(payload));
            } else if (operation == "ADD" || operation == "REVOKE") {
                stage = "proposals";
                oracle.proposals(std::move(payload), operation == "REVOKE");
            } else {
                require(false);
            }
            std::cout << "OK" << std::endl;
        }
        stage = "command_limit";
    } catch (...) {
        // Never echo command payloads, exception descriptions or native logs.
    }
    std::cout << "REJECT " << stage << std::endl;
    return 1;
}
