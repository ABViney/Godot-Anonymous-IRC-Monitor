extends Node
class_name TwitchIRCClient

var twitch_irc_url := "wss://irc-ws.chat.twitch.tv:443"
var socket : WebSocketPeer


signal connected_to_twitch
signal reconnected_to_twitch
signal disconnected_from_twitch

signal logged_in
signal channel_joined
signal chat_message_recieved(message : String)

var USERNAME := "justinfan12345"
@export var CHANNEL : String = ""

func connect_to_twitch_IRC():
	var err = socket.connect_to_url(twitch_irc_url)
	if err != OK:
		print_debug("Failed to connect to %s" % twitch_irc_url)
		return
	await(connected_to_twitch)
	socket.send_text("NICK %s" % USERNAME)
	await(logged_in)
	socket.send_text("JOIN #%s" % CHANNEL.to_lower())
	

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	socket = WebSocketPeer.new()
	assert(CHANNEL != "", "Error: CHANNEL must be set") # Just so I don't forget

var is_connected_to_twitch = false;

# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(_delta: float) -> void:
	socket.poll()
	var socket_state : WebSocketPeer.State = socket.get_ready_state()
	match socket_state:
		WebSocketPeer.STATE_OPEN:
			# STATE_OPEN means there's an open connection to a web socket
			# If this boolean is false while the connection is open, then we're
			# in the process of logging in
			if !is_connected_to_twitch:
				print_debug("Connection opened")
				is_connected_to_twitch = true
				connected_to_twitch.emit() # See connect_to_twitch_IRC
			else:
				while (socket.get_available_packet_count()):
					_handle_packets(socket.get_packet())
		_:
			pass

func _handle_packets(packets : PackedByteArray) -> void:
	# Multiple packets can be recieved at once, delimitted by a \r\n (Windows newline)
	var stringified_packets = packets.get_string_from_utf8().split("\r\n", false)
	for stringified_packet in stringified_packets:
		# Packets are formatted as: <address> <ID> <content>
		if OS.is_debug_build():
			print("> " + stringified_packet)
		
		# This makes a max of 3 splits, including the rest of the string in the last index
		# The first component is the origin/sender of the message
		var components : PackedStringArray = stringified_packet.split(" ", false, 3)
		
		# Occasionally twitch will send a "PING" message to determine if the connection should be kept open
		# The response should be "PONG <whatever Twitch sent after PING>"
		if (components[0] == "PING"):
			socket.send_text("PONG " + components[1])
		match components[1]: # Matching on the ID to determine how to handle
			"NOTICE":
				pass
			"001": # This is the first message from Twitch when successfully connected to IRC
				## Example: ":tmi.twitch.tv 001 justinfan12345 :Welcome, GLHF!"
				logged_in.emit()
			"353": # This is the ID of the response from Twitch when sucessfuly joining a channel
				channel_joined.emit()
			"PRIVMSG": # This is a chat message from a channel we're connected to
				## Example:
				## ":abviney!abviney@abviney.tmi.twitch.tv PRIVMSG #buzzblaize :hewwo?"
				# To get the content we escape the ":" that precedes the chat message
				var chat_message = components[3].right(-1)
				chat_message_recieved.emit(chat_message)
