require "test_helper"

# Players' photos: the same link across refreshes (so phones and the TV keep
# them cached), a new link for a new photo, and gone a day after upload.
class PlayerPhotoTest < ActionDispatch::IntegrationTest
  setup do
    @player = games(:weeknight).players.create!(name: "Cleo")
    @player.photo.attach(fixture_file_upload("avatar.png", "image/png"))
  end

  test "the photo link doesn't change between page loads" do
    # Just after a link window opens, so the next two hours stay inside it.
    window = PlayerPhotosController::WINDOW.to_i
    travel_to Time.zone.at(Time.current.to_i / window * window + 60)
    first = PlayerPhotosController.link_id(@player)
    travel 2.hours do
      assert_equal first, PlayerPhotosController.link_id(@player.reload)
    end
    get player_photo_path(first)
    assert_response :success
    assert_match(/max-age=21600/, response.headers["Cache-Control"])
  end

  test "a photo is hidden after a day, and the hourly sweep deletes it" do
    travel 25.hours do
      assert_not @player.reload.photo_saved?
      PlayerPhotoSweepJob.perform_now
      assert_not @player.reload.photo.attached?
    end
  end

  test "a newer photo survives the sweep" do
    PlayerPhotoSweepJob.perform_now
    assert @player.reload.photo_saved?
  end
end
