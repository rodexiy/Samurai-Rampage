local SpeechText = {}

-- The bytes that start a kana, a kanji or a full-width sign (U+3000 and up).
local JAPANESE_PATTERN = "[\xE3-\xE9]"
local FIRST_WIDE_CODE = 0x2000
local LATIN_WIDTH = 0.55
local NO_LINE_START = "、。，．！？!?」』）)…ー〜ぁぃぅぇぉっゃゅょァィゥェォッャュョ　*"

-- Splits a line into what must stay together: a Latin word, or one Japanese character along with the
-- punctuation that may not start a line. Returns each piece with its width in full-width characters.
local function SplitPieces(Message: string): { { Text: string, Width: number } }
	local Pieces: { { Text: string, Width: number } } = {}
	local WasLatin = false
	for _, Code in utf8.codes(Message) do
		local Letter = utf8.char(Code)
		local IsLatin = Code < FIRST_WIDE_CODE
		local Width = if IsLatin then LATIN_WIDTH else 1
		local Last = Pieces[#Pieces]

		if Last and ((IsLatin and WasLatin) or string.find(NO_LINE_START, Letter, 1, true)) then
			Last.Text ..= Letter
			Last.Width += Width
		else
			table.insert(Pieces, { Text = Letter, Width = Width })
		end
		WasLatin = IsLatin
	end

	return Pieces
end

-- HyperText only breaks a line at a space, and Japanese has none: this puts the line breaks in.
function SpeechText.WrapJapanese(Message: string, Limit: number): string
	if not string.find(Message, JAPANESE_PATTERN) then
		return Message
	end

	local Wrapped, Width = "", 0
	for _, Piece in SplitPieces(Message) do
		if Width > 0 and Width + Piece.Width > Limit then
			Wrapped ..= "\n"
			Width = 0
		end
		Wrapped ..= Piece.Text
		Width += Piece.Width
	end

	return Wrapped
end

return SpeechText
