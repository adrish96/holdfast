import Darwin
import Darwin.membership
import Foundation
import HoldfastCore

/// Holdfast's three data files. Each is replaced in one step, so it is never half written.
struct Store {
    enum File: String, CaseIterable { case list = "list.json", state = "state.json", current = "current.json" }
    let folder: String
    /// The user who installed Holdfast. They may read the list and the current block, and nothing else.
    let reader: uid_t?
    #if DEBUG
    var step: () -> Void = {}  // Called before and after every change, so tests can stop the service anywhere.
    #endif

    private func path(_ file: File) -> String { folder + "/" + file.rawValue }

    /// Nil when there is no such file. Empty when it cannot be one of ours. Throws when it is there but cannot be read just now.
    func read(_ file: File) throws -> Data? {
        let descriptor = open(path(file), O_RDONLY | O_NOFOLLOW_ANY | O_NONBLOCK | O_CLOEXEC)
        guard descriptor >= 0 else {
            if errno == ENOENT { return nil }
            if errno == ELOOP { return Data() }
            throw POSIXError(.EIO)
        }
        let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        var info = stat()
        guard fstat(descriptor, &info) == 0, info.st_mode & S_IFMT == S_IFREG, info.st_size < 1_000_000 else { return Data() }
        return try handle.read(upToCount: 1_000_000) ?? Data()
    }

    func write<T: Encodable>(_ file: File, _ value: T) throws {
        #if DEBUG
        step(); defer { step() }
        #endif
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let data = try encoder.encode(value), temporary = path(file) + ".tmp"
        unlink(temporary)
        let descriptor = open(temporary, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW_ANY | O_CLOEXEC, 0o600)
        guard descriptor >= 0 else { throw POSIXError(.EIO) }
        let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        do {
            try handle.write(contentsOf: data)
            if file != .state, let reader { try allowReading(descriptor, by: reader) }
            // F_FULLFSYNC also empties the drive's own cache, so a power cut cannot lose the record.
            guard fcntl(descriptor, F_FULLFSYNC) == 0 || fsync(descriptor) == 0, rename(temporary, path(file)) == 0 else { throw POSIXError(.EIO) }
        } catch { unlink(temporary); throw error }
    }

    func delete(_ file: File) throws {
        #if DEBUG
        step(); defer { step() }
        #endif
        unlink(path(file) + ".tmp")
        guard unlink(path(file)) == 0 || errno == ENOENT else { throw POSIXError(.EIO) }
    }

    /// Adds one entry to the file's access list: this user may read it. The mode stays 0600.
    private func allowReading(_ descriptor: Int32, by user: uid_t) throws {
        var person = [UInt8](repeating: 0, count: 16), list = acl_init(1), entry: acl_entry_t?, rights: acl_permset_t?
        defer { acl_free(UnsafeMutableRawPointer(list)) }
        guard mbr_uid_to_uuid(user, &person) == 0, acl_create_entry(&list, &entry) == 0, acl_set_tag_type(entry, ACL_EXTENDED_ALLOW) == 0,
              acl_set_qualifier(entry, person) == 0, acl_get_permset(entry, &rights) == 0, acl_clear_perms(rights) == 0,
              acl_add_perm(rights, ACL_READ_DATA) == 0, acl_set_permset(entry, rights) == 0,
              acl_set_fd_np(descriptor, list, ACL_TYPE_EXTENDED) == 0 else { throw POSIXError(.EPERM) }
    }
}
