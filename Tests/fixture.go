// Loopback-only contract fixture. No provider code and no microphone.
package main

import (
	"bytes"
	"context"
	"encoding/base64"
	"encoding/binary"
	"encoding/json"
	"fmt"
	"github.com/coder/websocket"
	"net"
	"net/http"
	"os"
	"strings"
	"time"
)

func main() {
	l, err := net.Listen("tcp4", "127.0.0.1:0")
	if err != nil {
		panic(err)
	}
	fmt.Println(l.Addr().(*net.TCPAddr).Port)
	os.Stdout.Close()
	http.Serve(l, http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.URL.Path == "/v1/models" || r.URL.Path == "/v1/chat/completions" {
			if r.Header.Get("Authorization") != "Bearer fixture" {
				w.WriteHeader(401)
				return
			}
			if r.URL.Path == "/v1/models" {
				fmt.Fprint(w, `{"data":[{"id":"model-b"},{"id":"model-a"},{"id":"model-b"}]}`)
				return
			}
			var request struct {
				Model    string
				Messages []struct {
					Role    string
					Content json.RawMessage
				}
			}
			if r.Method != "POST" || json.NewDecoder(r.Body).Decode(&request) != nil ||
				len(request.Messages) != 2 || request.Messages[0].Role != "system" ||
				request.Messages[1].Role != "user" {
				w.WriteHeader(400)
				return
			}
			if request.Model == "audio" {
				var parts []struct {
					Type  string
					Audio struct{ Data, Format string } `json:"input_audio"`
				}
				if !strings.Contains(string(request.Messages[0].Content), "测试指令") ||
					json.Unmarshal(request.Messages[1].Content, &parts) != nil ||
					len(parts) != 1 || parts[0].Type != "input_audio" || parts[0].Audio.Format != "wav" {
					w.WriteHeader(400)
					return
				}
				wav, err := base64.StdEncoding.DecodeString(parts[0].Audio.Data)
				if err != nil || len(wav) < 44 || string(wav[:4]) != "RIFF" ||
					string(wav[8:16]) != "WAVEfmt " || string(wav[36:40]) != "data" ||
					int(binary.LittleEndian.Uint32(wav[4:])) != len(wav)-8 ||
					int(binary.LittleEndian.Uint32(wav[40:])) != len(wav)-44 ||
					binary.LittleEndian.Uint16(wav[20:]) != 1 || binary.LittleEndian.Uint16(wav[22:]) != 1 ||
					binary.LittleEndian.Uint32(wav[24:]) != 16000 || binary.LittleEndian.Uint16(wav[34:]) != 16 {
					w.WriteHeader(400)
					return
				}
				switch {
				case bytes.Equal(wav[44:], make([]byte, 12800)):
					fmt.Fprint(w, `{"choices":[{"message":{"content":"[NO_SPEECH]"},"finish_reason":"stop"}]}`)
				case bytes.Equal(wav[44:], []byte{1, 2, 3, 4}):
					fmt.Fprint(w, `{"choices":[{"message":{"content":"直出结果"},"finish_reason":"stop"}]}`)
				default:
					w.WriteHeader(400)
				}
				return
			}
			if string(request.Messages[1].Content) != `"明天 3 点"` {
				w.WriteHeader(400)
				return
			}
			switch request.Model {
			case "slow":
				time.Sleep(2 * time.Second)
			case "redirect":
				http.Redirect(w, r, "/v1/models", http.StatusTemporaryRedirect)
				return
			case "model-a":
			default:
				w.WriteHeader(404)
				return
			}
			fmt.Fprint(w, `{"choices":[{"message":{"content":" 明天三点。 "},"finish_reason":"stop"}]}`)
			return
		}
		probe := r.URL.Path == "/v1/ws/wetype"
		if (!probe && r.URL.Path != "/v1/ws/doubao") || r.Header.Get("Authorization") != "Bearer "+string(bytes.Repeat([]byte("X"), 64)) {
			w.WriteHeader(401)
			return
		}
		c, err := websocket.Accept(w, r, nil)
		if err != nil {
			return
		}
		defer c.CloseNow()
		ctx, cancel := context.WithTimeout(context.Background(), 3*time.Second)
		defer cancel()
		t, b, err := c.Read(ctx)
		var first struct{ Type, Session string }
		if err != nil || t != websocket.MessageText || json.Unmarshal(b, &first) != nil || first.Type != "start" || first.Session == "" {
			return
		}
		for i := 0; i < 10; i++ {
			value := byte(i)
			if probe {
				value = 0
			}
			t, b, err = c.Read(ctx)
			if err != nil || t != websocket.MessageBinary || !bytes.Equal(b, bytes.Repeat([]byte{value}, 1280)) {
				return
			}
			if !probe && i == 3 {
				c.Write(ctx, websocket.MessageText, []byte(`{"type":"result","segments":[{"text":"明天两点"}]}`))
			}
		}
		t, b, err = c.Read(ctx)
		if err != nil || t != websocket.MessageText || string(b) != `{"type":"finish"}` {
			return
		}
		if !probe {
			c.Write(ctx, websocket.MessageText, []byte(`{"type":"result","segments":[{"text":"明天 "},{"text":"3 点","final":true}]}`))
		}
		c.Write(ctx, websocket.MessageText, []byte(`{"type":"done"}`))
		c.Close(websocket.StatusNormalClosure, "")
	}))
}
