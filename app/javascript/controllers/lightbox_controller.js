import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = [ "image", "dialog", "zoomedImage", "zoomedVideo", "download", "share", "save" ]

  open(event) {
    event.preventDefault()

    this.dialogTarget.showModal()
    this.#set(event.target.closest("a"))
  }

  reset() {
    this.zoomedImageTarget.src = ""
    this.zoomedImageTarget.hidden = false
    this.#stopVideo()
    this.downloadTarget.href = ""
    this.#setShare({ lightboxUrlValue: "", lightboxFilenameValue: "", lightboxTypeValue: "" })
    this.#setSave({ lightboxUrlValue: "", lightboxFilenameValue: "", lightboxTypeValue: "" })
  }

  #set(target) {
    if (target.dataset.lightboxMediaValue === "video") {
      this.zoomedImageTarget.hidden = true
      this.zoomedImageTarget.src = ""
      this.zoomedVideoTarget.hidden = false
      this.zoomedVideoTarget.poster = target.dataset.lightboxPosterValue || ""
      this.zoomedVideoTarget.src = target.href
    } else {
      this.#stopVideo()
      this.zoomedImageTarget.hidden = false
      this.zoomedImageTarget.src = target.href
    }

    this.downloadTarget.href = target.dataset.lightboxUrlValue;
    this.#setShare(target.dataset)
    this.#setSave(target.dataset)
  }

  #stopVideo() {
    this.zoomedVideoTarget.pause()
    this.zoomedVideoTarget.hidden = true
    this.zoomedVideoTarget.removeAttribute("poster")
    this.zoomedVideoTarget.removeAttribute("src")
    this.zoomedVideoTarget.load()
  }

  #setShare({ lightboxUrlValue, lightboxFilenameValue, lightboxTypeValue }) {
    this.shareTarget.dataset.webShareFilenameValue = lightboxFilenameValue
    this.shareTarget.dataset.webShareTypeValue = lightboxTypeValue
    this.shareTarget.dataset.webShareFilesValue = lightboxUrlValue
  }

  #setSave({ lightboxUrlValue, lightboxFilenameValue, lightboxTypeValue }) {
    this.saveTarget.dataset.saveFileFilenameValue = lightboxFilenameValue || ""
    this.saveTarget.dataset.saveFileTypeValue = lightboxTypeValue || ""
    this.saveTarget.dataset.saveFileUrlValue = lightboxUrlValue || ""
  }
}
