on run arguments
    set expectedID to item 1 of arguments
    set coverPath to item 2 of arguments
    with timeout of 5 seconds
        tell application id "com.apple.Music"
            set selectedTrack to current track
            if persistent ID of selectedTrack is not expectedID then return false
            if (count of artworks of selectedTrack) is 0 then return false
            set pictureData to raw data of artwork 1 of selectedTrack
            if persistent ID of current track is not expectedID then return false
        end tell
    end timeout

    set destination to open for access POSIX file coverPath with write permission
    try
        write pictureData to destination
    on error errorMessage number errorNumber
        close access destination
        error errorMessage number errorNumber
    end try
    close access destination
    return true
end run
