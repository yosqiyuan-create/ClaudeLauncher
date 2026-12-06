-- Claudeランチャー by Urushihara v1.3
-- アイコンに zip を重ねる → そのまま組み立て開始（画面は開かない）
-- アイコンをダブルクリック → 今までどおりの画面を開く
property appTitle : "Claudeランチャー by Urushihara v1.3"

on resDir()
	return (POSIX path of (path to me)) & "Contents/Resources/"
end resDir

on run
	set res to resDir()
	do shell script "/usr/bin/osascript -l JavaScript " & quoted form of (res & "ui.js") & " " & quoted form of res & " > /dev/null 2>&1 &"
end run

on open theItems
	set res to resDir()
	set zips to {}
	repeat with f in theItems
		set p to POSIX path of f
		if p ends with ".zip" then set end of zips to p
	end repeat
	if (count of zips) is 0 then
		display dialog "zip ファイルを重ねてください。" with title appTitle buttons {"OK"} default button 1 with icon caution
		return
	end if
	repeat with p in zips
		try
			do shell script "/bin/bash " & quoted form of (res & "launch.sh") & " " & quoted form of (p as text)
		on error errMsg
			display dialog "ターミナルを開けませんでした。" & return & return & errMsg with title appTitle buttons {"OK"} default button 1 with icon stop
		end try
	end repeat
end open
