import Foundation

final class ConfigWatcher {
  private let url: URL
  private let onChange: () -> Void
  private var source: DispatchSourceFileSystemObject?
  private var descriptor: Int32 = -1
  private var pending: DispatchWorkItem?

  init(url: URL, onChange: @escaping () -> Void) {
    self.url = url
    self.onChange = onChange
    arm()
  }

  deinit { stop() }

  private func arm() {
    stop()
    descriptor = open(url.path, O_EVTONLY)
    guard descriptor >= 0 else {
      DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in self?.arm() }
      return
    }
    let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: descriptor, eventMask: [.write, .delete, .rename, .extend], queue: .main)
    source.setEventHandler { [weak self] in
      guard let self else { return }
      let events = source.data
      self.schedule()
      if events.contains(.delete) || events.contains(.rename) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in self?.arm() }
      }
    }
    source.setCancelHandler { [descriptor] in close(descriptor) }
    source.resume()
    self.source = source
  }

  private func schedule() {
    pending?.cancel()
    let item = DispatchWorkItem { [weak self] in self?.onChange() }
    pending = item
    DispatchQueue.main.asyncAfter(deadline: .now() + 2, execute: item)
  }

  private func stop() {
    source?.cancel()
    source = nil
    descriptor = -1
  }
}
