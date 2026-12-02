import Foundation

/// O pouco de POSIX que a ponte precisa: socket Unix, `getpeereid` e escrita completa.
enum UnixSocket {
  enum Failure: Error, Equatable {
    case pathTooLong
    case alreadyRunning
    case system(String, Int32)
  }

  /// `sun_path` tem 104 bytes no macOS, contando o zero final.
  static let maxPathLength = 103

  private static func address(for path: String) throws -> sockaddr_un {
    var address = sockaddr_un()
    address.sun_family = sa_family_t(AF_UNIX)
    let bytes = Array(path.utf8)
    guard bytes.count <= maxPathLength else { throw Failure.pathTooLong }
    withUnsafeMutableBytes(of: &address.sun_path) { raw in
      raw.copyBytes(from: bytes)
      raw[bytes.count] = 0
    }
    address.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
    return address
  }

  private static func withSockaddr<Result>(
    _ address: sockaddr_un, _ body: (UnsafePointer<sockaddr>, socklen_t) -> Result
  ) -> Result {
    var copy = address
    return withUnsafePointer(to: &copy) {
      $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
        body($0, socklen_t(MemoryLayout<sockaddr_un>.size))
      }
    }
  }

  /// Abre uma conexão com o socket. `nil` quando ninguém atende (app fechado, arquivo velho).
  static func connect(path: String) -> Int32? {
    guard let address = try? address(for: path) else { return nil }
    let descriptor = socket(AF_UNIX, SOCK_STREAM, 0)
    guard descriptor >= 0 else { return nil }
    configure(descriptor)
    let result = withSockaddr(address) { Darwin.connect(descriptor, $0, $1) }
    guard result == 0 else {
      close(descriptor)
      return nil
    }
    return descriptor
  }

  /// Cria o socket de escuta com permissão `0600`. A pasta é criada com `0700` se faltar. Um
  /// arquivo de socket sem ninguém atrás (o app caiu) é trocado; com o app vivo, falha.
  static func listen(path: String, backlog: Int32 = 8) throws -> Int32 {
    let address = try address(for: path)
    let directory = URL(filePath: path).deletingLastPathComponent()
    try FileManager.default.createDirectory(
      at: directory, withIntermediateDirectories: true,
      attributes: [.posixPermissions: 0o700])

    if FileManager.default.fileExists(atPath: path) {
      if let probe = connect(path: path) {
        close(probe)
        throw Failure.alreadyRunning
      }
      unlink(path)
    }

    let descriptor = socket(AF_UNIX, SOCK_STREAM, 0)
    guard descriptor >= 0 else { throw Failure.system("socket", errno) }
    configure(descriptor)

    // A `umask` é do processo todo e outras threads criam arquivos: não a troque aqui. Com a
    // `umask` comum (022) o arquivo nasce sem permissão de escrita para o grupo e os outros, que
    // é o que `connect` exige, e o `chmod` fecha o resto logo em seguida. A pasta é `0700`.
    guard withSockaddr(address, { Darwin.bind(descriptor, $0, $1) }) == 0 else {
      let error = errno
      close(descriptor)
      throw Failure.system("bind", error)
    }
    chmod(path, 0o600)

    guard Darwin.listen(descriptor, backlog) == 0 else {
      let error = errno
      close(descriptor)
      unlink(path)
      throw Failure.system("listen", error)
    }
    return descriptor
  }

  /// O uid do outro lado da conexão, por `getpeereid`.
  static func peerUID(of descriptor: Int32) -> uid_t? {
    var uid: uid_t = 0
    var gid: gid_t = 0
    return getpeereid(descriptor, &uid, &gid) == 0 ? uid : nil
  }

  static func configure(_ descriptor: Int32) {
    var on: Int32 = 1
    setsockopt(descriptor, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
    // Um par parado não prende quem escreve para sempre.
    var timeout = timeval(tv_sec: 2, tv_usec: 0)
    setsockopt(
      descriptor, SOL_SOCKET, SO_SNDTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
  }

  static func makeNonBlocking(_ descriptor: Int32) {
    let flags = fcntl(descriptor, F_GETFL)
    _ = fcntl(descriptor, F_SETFL, flags | O_NONBLOCK)
  }

  /// Escreve tudo ou diz que não deu.
  static func writeAll(_ descriptor: Int32, _ data: Data) -> Bool {
    data.withUnsafeBytes { buffer in
      var offset = 0
      while offset < buffer.count {
        let written = write(descriptor, buffer.baseAddress! + offset, buffer.count - offset)
        if written < 0 {
          if errno == EINTR { continue }
          return false
        }
        offset += written
      }
      return true
    }
  }
}
