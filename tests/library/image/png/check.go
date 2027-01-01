package main

import (
	"bytes"
	"fmt"
	"image"
	"image/color"
	"image/png"
	"os"
	"os/exec"
	"path/filepath"
	"runtime"
	"strconv"
)

func must(err error) {
	if err != nil {
		panic(err)
	}
}

// Preserve even the color channels of fully transparent NRGBA samples.
func pixels(m image.Image, channels int) []byte {
	r := m.Bounds()
	p := make([]byte, 0, r.Dx()*r.Dy()*channels)
	for y := r.Min.Y; y < r.Max.Y; y++ {
		for x := r.Min.X; x < r.Max.X; x++ {
			c := color.NRGBAModel.Convert(m.At(x, y)).(color.NRGBA)
			p = append(p, c.R)
			if channels < 3 {
				if c.G != c.R || c.B != c.R {
					panic("expected grayscale")
				}
			} else {
				p = append(p, c.G, c.B)
			}
			if channels == 2 || channels == 4 {
				p = append(p, c.A)
			} else if c.A != 255 {
				panic("unexpected transparency")
			}
		}
	}
	return p
}

func trial(root, name string, data []byte, channels int) {
	dir := filepath.Join(root, name)
	must(os.Mkdir(dir, 0700))
	must(os.WriteFile(filepath.Join(dir, "reference"), data, 0600))
	img, err := png.Decode(bytes.NewReader(data))
	if channels < 0 {
		if err == nil {
			panic("Go accepted " + name)
		}
	} else {
		must(err)
	}

	w, h := 0, 0
	var want []byte
	if channels > 0 {
		w, h = img.Bounds().Dx(), img.Bounds().Dy()
		want = pixels(img, channels)
		must(os.WriteFile(filepath.Join(dir, "plain"), want, 0600))
	}
	script, err := filepath.Abs("tests/library/image/png/compare.mjs")
	must(err)
	cmd := exec.Command("node", script, os.Args[1], strconv.Itoa(w), strconv.Itoa(h), strconv.Itoa(channels))
	cmd.Dir, cmd.Stderr = dir, os.Stderr
	must(cmd.Run())
	if channels <= 0 {
		fmt.Println("Wavelet refused", name)
		return
	}

	raw, err := os.ReadFile(filepath.Join(dir, "stored"))
	must(err)
	source := bytes.NewReader(raw)
	actual, err := png.Decode(source)
	must(err)
	if actual.Bounds() != img.Bounds() || !bytes.Equal(pixels(actual, channels), want) || source.Len() != 0 {
		panic("Go decoded different samples or trailing bytes for " + name)
	}
	fmt.Println("Go and Wavelet PNG samples matched", name, len(want))
}

func main() {
	root, err := os.MkdirTemp("", "wavelet-png")
	must(err)
	defer os.RemoveAll(root)
	rect := image.Rect(0, 0, 47, 29)
	for _, c := range []int{1, 3, 4} {
		var m image.Image
		if c == 1 {
			img := image.NewGray(rect)
			for i := range img.Pix {
				img.Pix[i] = byte(i * 193)
			}
			m = img
		} else {
			img := image.NewNRGBA(rect)
			for i := 0; i < len(img.Pix); i += 4 {
				img.Pix[i], img.Pix[i+1], img.Pix[i+2], img.Pix[i+3] = byte(255-i), byte(i/4), byte(i/8), 255
				if c == 4 {
					img.Pix[i+3] = []byte{0, 1, 254, 255}[i/4%4]
				}
			}
			m = img
		}
		var b bytes.Buffer
		must(png.Encode(&b, m))
		trial(root, fmt.Sprintf("channels-%d", c), b.Bytes(), c)
	}
	if os.Getenv("WVL_LIBRARY_PNG_CORPUS") == "1" {
		for _, fixture := range []struct {
			file string
			c    int
		}{
			{"pngsuite/basn0g08", 1}, {"pngsuite/basn4a08", 2}, {"pngsuite/basn2c08", 3}, {"pngsuite/basn6a08", 4},
			{"pngsuite/ftp0n0g08", 1}, {"pngsuite/ftp0n2c08", 3}, {"pngsuite/ftbrn2c08", 0},
			{"gray-gradient", 1}, {"benchGray", 1}, {"benchRGB", 3}, {"benchNRGBA-opaque", 4}, {"benchNRGBA-gradient", 4},
			{"benchPaletted", 0}, {"benchRGB-interlace", 0}, {"gray-gradient.interlaced", 0},
			{"invalid-crc32", -1}, {"invalid-noend", -1}, {"invalid-palette", 0}, {"invalid-trunc", -1}, {"invalid-zlib", -1},
		} {
			name := fixture.file + ".png"
			data, err := os.ReadFile(filepath.Join(runtime.GOROOT(), "src", "image", "png", "testdata", name))
			must(err)
			trial(root, filepath.Base(name), data, fixture.c)
		}
	}
}
