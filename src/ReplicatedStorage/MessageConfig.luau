-- What a central message box holds, shared by the server (MessageService) and the client (MessageController).
local MessageConfig = {}

export type Kind = "Info" | "Warning" | "Error"
export type Message = {
	Title: string,
	Body: string,
	Kind: Kind?,
	-- Text of the button that closes the message. Defaults to "OK".
	Button: string?,
}

local MAX_TITLE = 60
local MAX_BODY = 400
local MAX_BUTTON = 24
local KINDS: { [string]: boolean } = { Info = true, Warning = true, Error = true }

local function Clip(Text: any, Max: number): string?
	if typeof(Text) ~= "string" or Text == "" then
		return nil
	end

	return string.sub(Text, 1, Max)
end

-- Returns a clean copy of a message, or nil when it has no title or body.
function MessageConfig.Sanitize(Message: any): Message?
	if typeof(Message) ~= "table" then
		return nil
	end

	local Title = Clip(Message.Title, MAX_TITLE)
	local Body = Clip(Message.Body, MAX_BODY)
	if not Title or not Body then
		return nil
	end

	return {
		Title = Title,
		Body = Body,
		Kind = if KINDS[Message.Kind] then Message.Kind else "Info",
		Button = Clip(Message.Button, MAX_BUTTON),
	}
end

return MessageConfig
