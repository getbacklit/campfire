require "application_system_test_case"

class SavingFilesTest < ApplicationSystemTestCase
  setup do
    sign_in "jz@37signals.com"

    @moon = post_file "moon.jpg", "image/jpeg"
    @earth = post_file "earth.png", "image/png"
    @video = post_file "alpha-centuri.mov", "video/quicktime"
  end

  test "the photo viewer has a Save button" do
    join_room rooms(:designers)
    open_lightbox @moon

    assert_selector ".lightbox__btn--save", visible: true
  end

  test "saving a photo shares the original file" do
    join_room rooms(:designers)
    stub_share_sheet
    open_lightbox @moon
    save_photo_button.click

    assert_shared [ "moon.jpg" ]
    assert_shared_types [ "image/jpeg" ]
  end

  test "the chat shows a video with no Save button" do
    join_room rooms(:designers)

    assert_selector "##{dom_id(@video)} video.message__attachment"
    assert_no_selector "##{dom_id(@video)} .message__save-btn"
    assert_no_selector "##{dom_id(@video)} .lightbox__btn--save"
  end

  test "the video viewer has the same Save button as a photo" do
    join_room rooms(:designers)
    open_lightbox @video

    assert_selector ".lightbox__video", visible: true
    assert_selector ".lightbox__btn--save", visible: true
    assert_no_selector ".message__save-btn"
  end

  test "saving a video shares the original file" do
    join_room rooms(:designers)
    stub_share_sheet
    open_lightbox @video
    save_photo_button.click

    assert_shared [ "alpha-centuri.mov" ]
    assert_shared_types [ "video/quicktime" ]
  end

  test "a photo that took too long to download waits for another tap" do
    join_room rooms(:designers)
    stub_share_sheet refusing: 1
    open_lightbox @moon
    save_photo_button.click

    assert_selector ".lightbox__btn--save[aria-label='Ready, tap to save']"
    assert_shared []

    save_photo_button.click

    assert_shared [ "moon.jpg" ]
    assert_no_selector ".lightbox__btn--save[aria-label='Ready, tap to save']"
  end

  test "a video that took too long to download waits for another tap" do
    join_room rooms(:designers)
    stub_share_sheet refusing: 1
    open_lightbox @video
    save_photo_button.click

    assert_selector ".lightbox__btn--save[aria-label='Ready, tap to save']"
    assert_shared []

    save_photo_button.click

    assert_shared [ "alpha-centuri.mov" ]
  end

  test "a wide video stays inside the chat on a phone" do
    video = post_wide_video
    join_room rooms(:designers)
    page.driver.browser.manage.window.resize_to(390, 844)

    assert_selector "##{dom_id(video)} video.message__attachment"
    assert_no_selector "##{dom_id(video)} .message__save-btn"

    overflow = page.evaluate_script <<~JS
      (() => {
        const message = document.querySelector("##{dom_id(video)}")
        const body = message.querySelector(".message__body")
        const clip = message.querySelector("video.message__attachment")
        const bodyBox = body.getBoundingClientRect()
        const videoBox = clip.getBoundingClientRect()
        return {
          videoRight: videoBox.right,
          bodyRight: bodyBox.right,
          videoWidth: videoBox.width,
          bodyWidth: bodyBox.width,
          viewportWidth: window.innerWidth
        }
      })()
    JS

    assert overflow["videoRight"] <= overflow["bodyRight"] + 1,
      "Video right #{overflow["videoRight"]} overflowed chat body right #{overflow["bodyRight"]}"
    assert overflow["videoWidth"] <= overflow["bodyWidth"] + 1,
      "Video width #{overflow["videoWidth"]} overflowed chat body width #{overflow["bodyWidth"]}"
    assert overflow["videoRight"] <= overflow["viewportWidth"] + 1,
      "Video right #{overflow["videoRight"]} overflowed viewport width #{overflow["viewportWidth"]}"
  ensure
    page.driver.browser.manage.window.resize_to(1400, 1400)
  end

  test "moving to another picture drops the one waiting for another tap" do
    join_room rooms(:designers)
    stub_share_sheet refusing: 1
    open_lightbox @moon
    save_photo_button.click
    assert_selector ".lightbox__btn--save[aria-label='Ready, tap to save']"

    find("body").send_keys(:escape)
    assert_selector ".lightbox__btn--save[data-save-file-url-value='']", visible: :all
    open_lightbox @earth
    assert_no_selector ".lightbox__btn--save[aria-label='Ready, tap to save']"
    save_photo_button.click

    assert_shared [ "earth.png" ]
  end

  test "Save downloads the file when the browser cannot share files" do
    join_room rooms(:designers)
    stub_no_file_share
    open_lightbox @moon
    save_photo_button.click

    assert_downloaded [ @moon ]
  end

  private
    def post_file(filename, content_type)
      rooms(:designers).messages.create_with_attachment! creator: users(:jz), client_message_id: filename,
        attachment: { io: file_fixture(filename).open, filename: filename, content_type: content_type }
    end

    def post_wide_video
      @wide_video_file = Tempfile.new([ "wide-chat-video", ".mp4" ])
      @wide_video_file.close
      system "ffmpeg", "-y", "-v", "error", "-f", "lavfi", "-i", "testsrc=size=1280x720:rate=1",
        "-t", "1", "-pix_fmt", "yuv420p", @wide_video_file.path, exception: true

      rooms(:designers).messages.create_with_attachment! creator: users(:jz), client_message_id: "wide-chat-video",
        attachment: { io: File.open(@wide_video_file.path), filename: "wide-chat-video.mp4", content_type: "video/mp4" }
    end

    def stub_share_sheet(refusing: 0)
      page.execute_script <<~JS
        window.sharedFiles = []
        window.sharedTypes = []
        let refusals = #{refusing}

        navigator.canShare = ({ files = [] }) => files.length > 0
        navigator.share = async ({ files, url, title, text }) => {
          if (url || title || text) {
            throw new DOMException("Save shares only the file", "DataError")
          }

          if (refusals > 0) {
            refusals--
            throw new DOMException("Permission denied", "NotAllowedError")
          }

          window.sharedFiles.push(...files.map(file => file.name))
          window.sharedTypes.push(...files.map(file => file.type))
        }
      JS
    end

    def stub_no_file_share
      page.execute_script <<~JS
        window.savedDownloads = []
        navigator.canShare = () => false
        navigator.share = undefined

        HTMLAnchorElement.prototype.click = function() {
          window.savedDownloads.push(this.href)
        }
      JS
    end

    def open_lightbox(message)
      find("##{dom_id(message)} .message__body-content [data-action~='lightbox#open']").click
    end

    def save_photo_button
      find(".lightbox__btn--save")
    end

    def assert_shared(filenames)
      page.document.synchronize(10) do
        shared = page.evaluate_script("window.sharedFiles")
        raise Capybara::ExpectationNotMet, "Shared #{shared.inspect}; state #{save_state}" unless shared == filenames
      end
    end

    def assert_shared_types(types)
      assert_equal types, page.evaluate_script("window.sharedTypes")
    end

    def assert_downloaded(messages)
      page.document.synchronize(10) do
        downloads = page.evaluate_script("window.savedDownloads") || []
        expected = messages.map { |message| rails_blob_path(message.attachment, disposition: "attachment", only_path: true) }
        matched = downloads.length == expected.length && downloads.zip(expected).all? { |href, path| href.include?(path) }
        raise Capybara::ExpectationNotMet, "Downloaded #{downloads.inspect}; state #{save_state}" unless matched
      end
    end

    def save_state
      page.evaluate_script("[...document.querySelectorAll('[data-controller~=\"save-file\"]')].map(el => ({ label: el.getAttribute('aria-label'), state: el.dataset.saveFileStateValue, url: el.dataset.saveFileUrlValue }))")
    end
end
