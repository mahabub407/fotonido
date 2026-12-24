package app

import (
	"bytes"
	"crypto/rand"
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"io"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"testing"
	"time"
)

func randBytes(t *testing.T, n int) []byte {
	t.Helper()
	b := make([]byte, n)
	if _, err := rand.Read(b); err != nil {
		t.Fatal(err)
	}
	return b
}

func sum(b []byte) string {
	h := sha256.Sum256(b)
	return hex.EncodeToString(h[:])
}

func newStore(t *testing.T) *Store {
	t.Helper()
	s, err := OpenStore(t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { s.Close() })
	return s
}

func putAll(t *testing.T, s *Store, dev string, m FileMeta, data []byte) BeginResult {
	t.Helper()
	r, err := s.Begin(dev, "Rina's phone", m)
	if err != nil {
		t.Fatal(err)
	}
	if r.Done {
		return r
	}
	_, res, err := s.Write(r.UploadID, r.Offset, bytes.NewReader(data[r.Offset:]))
	if err != nil {
		t.Fatal(err)
	}
	if res == nil || !res.Done {
		t.Fatalf("not done: %+v", res)
	}
	return *res
}

func TestUploadSavesFileInDateFolder(t *testing.T) {
	s := newStore(t)
	data := randBytes(t, 300_000)
	taken := time.Date(2026, 3, 14, 10, 0, 0, 0, time.Local).UnixMilli()
	r := putAll(t, s, "d1", FileMeta{LocalID: "a1", Name: "IMG_0001.JPG", Size: int64(len(data)), SHA256: sum(data), Taken: taken}, data)
	if r.Path != "Rina's phone/2026/2026-03/IMG_0001.JPG" {
		t.Fatalf("path %q", r.Path)
	}
	got, err := os.ReadFile(filepath.Join(s.Root(), filepath.FromSlash(r.Path)))
	if err != nil || !bytes.Equal(got, data) {
		t.Fatal("file content differs")
	}
	st, _ := os.Stat(filepath.Join(s.Root(), filepath.FromSlash(r.Path)))
	if st.ModTime().UnixMilli() != taken {
		t.Fatalf("mtime %v", st.ModTime())
	}
	if files, _ := s.Stats(); files != 1 {
		t.Fatalf("files=%d", files)
	}
}

func TestResumeAfterBrokenConnection(t *testing.T) {
	s := newStore(t)
	data := randBytes(t, 1_000_000)
	m := FileMeta{LocalID: "v1", Name: "VID.mp4", Size: int64(len(data)), SHA256: sum(data)}
	r, err := s.Begin("d1", "Phone", m)
	if err != nil {
		t.Fatal(err)
	}
	// The connection drops after 400 KB.
	broken := io.MultiReader(bytes.NewReader(data[:400_000]), errReader{})
	off, _, err := s.Write(r.UploadID, 0, broken)
	if err == nil || off != 400_000 {
		t.Fatalf("off=%d err=%v", off, err)
	}
	// Wrong offset is refused and tells us where to continue.
	if cur, _, err := s.Write(r.UploadID, 10, bytes.NewReader(data[10:])); !errors.Is(err, ErrBadOffset) || cur != 400_000 {
		t.Fatalf("cur=%d err=%v", cur, err)
	}
	// Asking again gives the same upload and the saved offset.
	r2, err := s.Begin("d1", "Phone", m)
	if err != nil || r2.UploadID != r.UploadID || r2.Offset != 400_000 {
		t.Fatalf("%+v %v", r2, err)
	}
	_, res, err := s.Write(r.UploadID, 400_000, bytes.NewReader(data[400_000:]))
	if err != nil || res == nil || res.SHA256 != sum(data) {
		t.Fatalf("%+v %v", res, err)
	}
}

type errReader struct{}

func (errReader) Read([]byte) (int, error) { return 0, errors.New("connection reset") }

func TestResumeSurvivesRestart(t *testing.T) {
	dir := t.TempDir()
	s, _ := OpenStore(dir)
	data := randBytes(t, 50_000)
	m := FileMeta{LocalID: "x", Name: "a.jpg", Size: int64(len(data))}
	r, _ := s.Begin("d", "P", m)
	s.Write(r.UploadID, 0, bytes.NewReader(data[:20_000]))
	s.Close()

	s2, err := OpenStore(dir)
	if err != nil {
		t.Fatal(err)
	}
	defer s2.Close()
	r2, err := s2.Begin("d", "P", m)
	if err != nil || r2.Offset != 20_000 {
		t.Fatalf("%+v %v", r2, err)
	}
	_, res, err := s2.Write(r2.UploadID, 20_000, bytes.NewReader(data[20_000:]))
	if err != nil || !res.Done {
		t.Fatal(err)
	}
}

func TestDamagedFileIsRejected(t *testing.T) {
	s := newStore(t)
	data := randBytes(t, 10_000)
	m := FileMeta{LocalID: "x", Name: "a.jpg", Size: int64(len(data)), SHA256: sum(data)}
	r, _ := s.Begin("d", "P", m)
	bad := append([]byte{}, data...)
	bad[5000] ^= 0xff
	_, _, err := s.Write(r.UploadID, 0, bytes.NewReader(bad))
	if !errors.Is(err, ErrHashMismatch) {
		t.Fatalf("err=%v", err)
	}
	if files, _ := s.Stats(); files != 0 {
		t.Fatal("damaged file was kept")
	}
	if len(s.Have("d", []FileMeta{m})) != 0 {
		t.Fatal("damaged file counted as backed up")
	}
	// It can be sent again from the start.
	r2, err := s.Begin("d", "P", m)
	if err != nil || r2.Offset != 0 {
		t.Fatalf("%+v %v", r2, err)
	}
}

func TestTooMuchDataRejected(t *testing.T) {
	s := newStore(t)
	data := randBytes(t, 1000)
	r, _ := s.Begin("d", "P", FileMeta{LocalID: "x", Name: "a.jpg", Size: 900})
	if _, _, err := s.Write(r.UploadID, 0, bytes.NewReader(data)); !errors.Is(err, ErrTooMuchData) {
		t.Fatalf("err=%v", err)
	}
}

func TestDuplicatesAreNotSavedTwice(t *testing.T) {
	s := newStore(t)
	data := randBytes(t, 5000)
	putAll(t, s, "d1", FileMeta{LocalID: "a", Name: "a.jpg", Size: 5000, SHA256: sum(data)}, data)
	// Same photo from a second phone, hash known up front: nothing to send.
	r, err := s.Begin("d2", "Other", FileMeta{LocalID: "zz", Name: "copy.jpg", Size: 5000, SHA256: sum(data)})
	if err != nil || !r.Done {
		t.Fatalf("%+v %v", r, err)
	}
	// Same photo from the browser (no hash): sent, then recognised and not stored again.
	r = putAll(t, s, "d3", FileMeta{LocalID: "b.jpg", Name: "b.jpg", Size: 5000}, data)
	if !strings.HasSuffix(r.Path, "a.jpg") {
		t.Fatalf("path %s", r.Path)
	}
	if files, _ := s.Stats(); files != 1 {
		t.Fatalf("files=%d", files)
	}
	if len(s.Have("d3", []FileMeta{{LocalID: "b.jpg", Size: 5000}})) != 1 {
		t.Fatal("browser copy not remembered")
	}
}

func TestSameNameDifferentPhotoKeepsBoth(t *testing.T) {
	s := newStore(t)
	a, b := randBytes(t, 3000), randBytes(t, 3001)
	ra := putAll(t, s, "d", FileMeta{LocalID: "1", Name: "image.jpg", Size: 3000, Taken: 1}, a)
	rb := putAll(t, s, "d", FileMeta{LocalID: "2", Name: "image.jpg", Size: 3001, Taken: 1}, b)
	if ra.Path == rb.Path || !strings.HasSuffix(rb.Path, "image (2).jpg") {
		t.Fatalf("%s %s", ra.Path, rb.Path)
	}
}

func TestEditedPhotoIsBackedUpAgain(t *testing.T) {
	s := newStore(t)
	a := randBytes(t, 3000)
	putAll(t, s, "d", FileMeta{LocalID: "1", Name: "p.jpg", Size: 3000, Modified: 100}, a)
	if len(s.Have("d", []FileMeta{{LocalID: "1", Size: 3000, Modified: 100}})) != 1 {
		t.Fatal("should have it")
	}
	if len(s.Have("d", []FileMeta{{LocalID: "1", Size: 3000, Modified: 200}})) != 0 {
		t.Fatal("edited version should be sent")
	}
}

func TestIndexSurvivesHalfWrittenLine(t *testing.T) {
	dir := t.TempDir()
	s, _ := OpenStore(dir)
	data := randBytes(t, 100)
	putAll(t, s, "d", FileMeta{LocalID: "1", Name: "p.jpg", Size: 100}, data)
	s.Close()
	f, _ := os.OpenFile(filepath.Join(dir, ".keepmyphotos", "index.jsonl"), os.O_APPEND|os.O_WRONLY, 0)
	f.WriteString(`{"sha256":"abc","pa`) // power cut in the middle of a write
	f.Close()
	s2, err := OpenStore(dir)
	if err != nil {
		t.Fatal(err)
	}
	if files, _ := s2.Stats(); files != 1 {
		t.Fatalf("files=%d", files)
	}
	data2 := randBytes(t, 50)
	putAll(t, s2, "d", FileMeta{LocalID: "2", Name: "q.jpg", Size: 50}, data2)
	s2.Close()
	s3, _ := OpenStore(dir)
	defer s3.Close()
	if files, _ := s3.Stats(); files != 2 {
		t.Fatalf("files after reopen=%d", files)
	}
}

func TestVerifyRehashesFromDisk(t *testing.T) {
	s := newStore(t)
	a, b := randBytes(t, 2000), randBytes(t, 2000)
	ra := putAll(t, s, "d", FileMeta{LocalID: "1", Name: "a.jpg", Size: 2000}, a)
	rb := putAll(t, s, "d", FileMeta{LocalID: "2", Name: "b.jpg", Size: 2000}, b)
	got := s.Verify([]string{ra.SHA256, rb.SHA256, sum([]byte("never sent"))})
	if len(got) != 2 {
		t.Fatalf("verified %v", got)
	}
	// Someone deletes one file and damages... the other on the computer.
	os.Remove(filepath.Join(s.Root(), filepath.FromSlash(ra.Path)))
	os.WriteFile(filepath.Join(s.Root(), filepath.FromSlash(rb.Path)), []byte("oops"), 0o644)
	if got := s.Verify([]string{ra.SHA256, rb.SHA256}); len(got) != 0 {
		t.Fatalf("missing or changed files must not verify: %v", got)
	}
}

func TestDiskFullRefusesUpload(t *testing.T) {
	s := newStore(t)
	s.freeSpace = func(string) (uint64, error) { return 600 << 20, nil }
	if _, err := s.Begin("d", "P", FileMeta{LocalID: "1", Name: "big.mp4", Size: 200 << 20}); !errors.Is(err, ErrDiskFull) {
		t.Fatalf("err=%v", err)
	}
	if _, err := s.Begin("d", "P", FileMeta{LocalID: "2", Name: "small.jpg", Size: 10 << 20}); err != nil {
		t.Fatalf("err=%v", err)
	}
}

func TestUnsafeNamesAreCleaned(t *testing.T) {
	s := newStore(t)
	data := randBytes(t, 10)
	cases := map[string]string{
		"../../etc/passwd": "passwd",
		`..\..\win.ini`:    "win.ini",
		"CON.jpg":          "_CON.jpg",
		"a:b*c?.jpg":       "a_b_c_.jpg",
		"":                 "photo",
		"..":               "photo",
		".keepmyphotos":    "keepmyphotos",
		"ছবি.jpg":          "ছবি.jpg",
	}
	i := 0
	for in, want := range cases {
		i++
		d := append(randBytes(t, 10), byte(i))
		r := putAll(t, s, "d", FileMeta{LocalID: in + "x", Name: in, Size: int64(len(d)), Taken: 1}, d)
		got := strings.TrimSuffix(strings.TrimSuffix(filenameFromPath(r.Path), " (2)"), " (3)")
		if got != want {
			t.Errorf("%q -> %q, want %q", in, r.Path, want)
		}
		if !strings.HasPrefix(r.Path, "Rina's phone/") {
			t.Errorf("escaped the folder: %s", r.Path)
		}
	}
	_ = data
	if got := safeName("bad/phone\x00name", "Phone"); got != "bad_phonename" {
		t.Errorf("device name %q", got)
	}
}

func TestEmptyFile(t *testing.T) {
	s := newStore(t)
	r, err := s.Begin("d", "P", FileMeta{LocalID: "e", Name: "empty.txt", Size: 0})
	if err != nil || !r.Done {
		t.Fatalf("%+v %v", r, err)
	}
}

func TestParallelUploads(t *testing.T) {
	s := newStore(t)
	var wg sync.WaitGroup
	errs := make(chan error, 20)
	for i := 0; i < 20; i++ {
		wg.Add(1)
		go func(i int) {
			defer wg.Done()
			data := make([]byte, 20_000+i)
			rand.Read(data)
			m := FileMeta{LocalID: string(rune('a' + i)), Name: "same.jpg", Size: int64(len(data)), SHA256: sum(data), Taken: 1}
			r, err := s.Begin("d", "P", m)
			if err != nil {
				errs <- err
				return
			}
			for off := int64(0); off < m.Size; off += 7000 {
				end := off + 7000
				if end > m.Size {
					end = m.Size
				}
				if _, _, err := s.Write(r.UploadID, off, bytes.NewReader(data[off:end])); err != nil {
					errs <- err
					return
				}
				_ = s.ActiveUploads()
			}
		}(i)
	}
	wg.Wait()
	close(errs)
	for err := range errs {
		t.Fatal(err)
	}
	if files, _ := s.Stats(); files != 20 {
		t.Fatalf("files=%d", files)
	}
}
