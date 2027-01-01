import { Controller } from "@hotwired/stimulus"

const LABELS = { downloading: "Downloading…", ready: "Ready, tap to save", failed: "Couldn't save this file" }

export default class extends Controller {
  static values = {
    url: String,
    filename: String,
    type: String,
    prefetch: { type: Boolean, default: false },
    state: String,
    progress: Number
  }

  #file
  #download
  #pending
  #generation = 0
  #label

  initialize() {
    this.#label = this.element.getAttribute("aria-label") || this.element.querySelector(".for-screen-reader")?.textContent?.trim()
  }

  connect() {
    this.#maybePrefetch()
  }

  disconnect() {
    this.#reset()
  }

  urlValueChanged() {
    this.#reset()
    this.#maybePrefetch()
  }

  progressValueChanged() {
    this.element.style.setProperty("--save-file-progress", this.progressValue)
  }

  stateValueChanged() {
    this.element.ariaBusy = this.stateValue === "downloading"

    if (LABELS[this.stateValue]) {
      this.element.ariaLabel = LABELS[this.stateValue]
    } else if (this.#label) {
      this.element.ariaLabel = this.#label
    } else {
      this.element.removeAttribute("aria-label")
    }
  }

  prepare() {
    this.#maybePrefetch({ force: true })
  }

  async save() {
    if (!this.urlValue) return

    if (!this.#canShareFile()) {
      this.#startDownload()
      return
    }

    if (this.stateValue === "ready" && this.#file) {
      await this.#shareFile({ afterDownload: false })
    } else if (this.stateValue !== "downloading" && this.stateValue !== "sharing") {
      await this.#downloadAndShare()
    }
  }

  get #shareableType() {
    return this.typeValue || "application/octet-stream"
  }

  #canShareFile() {
    const file = new File([], this.filenameValue || "file", { type: this.#shareableType })
    return Boolean(navigator.canShare?.({ files: [ file ] }))
  }

  #maybePrefetch({ force = false } = {}) {
    if (!this.urlValue || this.#file || this.#pending) return
    if (!force && !this.prefetchValue) return
    if (!this.#canShareFile()) return

    const generation = this.#generation
    this.#pending = this.#downloadFile().then((file) => {
      if (generation === this.#generation) this.#file = file
      return file
    })
    this.#pending.catch((error) => {
      if (error.name !== "AbortError" && generation === this.#generation) this.#pending = null
    })
  }

  async #downloadAndShare() {
    this.stateValue = "downloading"

    try {
      this.#file = await this.#ensureFile()
      await this.#shareFile({ afterDownload: true })
    } catch (error) {
      if (error.name !== "AbortError") this.#fail()
    }
  }

  async #ensureFile() {
    if (this.#file) return this.#file

    if (!this.#pending) {
      const generation = this.#generation
      this.#pending = this.#downloadFile().then((file) => {
        if (generation === this.#generation) this.#file = file
        return file
      })
    }

    return this.#pending
  }

  async #downloadFile() {
    this.#download = new AbortController()

    const response = await fetch(this.urlValue, { signal: this.#download.signal, credentials: "same-origin" })

    if (response.ok) {
      const filename = this.filenameValue || "campfire-file"
      const type = this.typeValue || response.headers.get("Content-Type")?.split(";")[0] || "application/octet-stream"
      return new File(await this.#readWithProgress(response), filename, { type })
    } else {
      throw new Error(`Download failed with ${response.status}`)
    }
  }

  async #readWithProgress(response) {
    const size = Number(response.headers.get("Content-Length"))
    const reader = response.body?.getReader()

    if (!reader) {
      return [ new Uint8Array(await response.arrayBuffer()) ]
    }

    const chunks = []
    let received = 0

    for (let chunk = await reader.read(); !chunk.done; chunk = await reader.read()) {
      chunks.push(chunk.value)
      received += chunk.value.length

      if (size) this.progressValue = Math.min(received / size, 1)
    }

    return chunks
  }

  async #shareFile({ afterDownload }) {
    const file = this.#file
    this.stateValue = "sharing"

    try {
      await navigator.share({ files: [ file ] })

      if (this.#file === file) this.#reset({ keepFile: true })
    } catch (error) {
      if (this.#file === file) this.#shareRefused(error, { afterDownload })
    }
  }

  // The browser opens the share sheet only within a few seconds of the tap. When the download took longer, the file
  // waits for another tap.
  #shareRefused(error, { afterDownload }) {
    if (error.name === "NotAllowedError" && afterDownload && this.#visible) {
      this.stateValue = "ready"
    } else if (error.name === "AbortError" || afterDownload && error.name === "NotAllowedError") {
      this.#reset({ keepFile: true })
    } else {
      this.#fail()
    }
  }

  get #visible() {
    return this.element.getClientRects().length > 0
  }

  #startDownload() {
    const link = document.createElement("a")
    link.href = this.urlValue
    if (this.filenameValue) link.download = this.filenameValue
    link.rel = "noopener"
    document.body.append(link)
    link.click()
    link.remove()
  }

  #fail() {
    this.#reset()
    requestAnimationFrame(() => this.stateValue = "failed")
  }

  #reset({ keepFile = false } = {}) {
    this.#generation++
    this.#download?.abort()
    this.#download = null
    this.#pending = null
    if (!keepFile) this.#file = null
    this.stateValue = ""
    this.progressValue = 0
  }
}
