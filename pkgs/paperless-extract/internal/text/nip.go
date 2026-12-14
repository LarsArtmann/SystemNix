package text

import "regexp"

// NIP is a Polish tax number as printed on a document.
type NIP struct {
	// Digits is the ten digits without separators.
	Digits string
	// Span is the number as printed.
	Span  string
	Start int
	// Valid reports whether the checksum held. OCR noise on scans makes many
	// fail; they are still returned so a reviewer can see them.
	Valid bool
}

// A NIP is ten digits in the grouped shape 123-456-78-90, printed with
// hyphens, with spaces or without separators. The boundary groups keep a
// ten-digit window out of a longer digit run (an IBAN), which the Go regular
// expression engine cannot express as a look-around.
var nipPattern = regexp.MustCompile(`(?:^|\D)(\d{3})[- ]?(\d{3})[- ]?(\d{2})[- ]?(\d{2})(?:\D|$)`)

var nipWeights = [...]int{6, 5, 7, 2, 3, 4, 5, 6, 7}

// PlaceholderNIP is what Polish tills print when the buyer is anonymous.
const PlaceholderNIP = "0000000000"

// ValidNIP reports whether digits is a well-formed ten-digit NIP: the last
// digit equals the weighted sum of the first nine modulo 11, and a remainder
// of 10 is never issued.
func ValidNIP(digits string) bool {
	if len(digits) != 10 {
		return false
	}
	sum := 0
	for i, w := range nipWeights {
		if digits[i] < '0' || digits[i] > '9' || digits[9] < '0' || digits[9] > '9' {
			return false
		}
		sum += int(digits[i]-'0') * w
	}
	remainder := sum % 11
	return remainder != 10 && remainder == int(digits[9]-'0')
}

// FindNIPs returns every NIP-shaped number in s, in document order, each
// distinct digit string once.
func FindNIPs(s string) []NIP {
	var out []NIP
	seen := map[string]bool{}
	for _, m := range nipPattern.FindAllStringSubmatchIndex(s, -1) {
		var b strings.Builder
		for _, g := range m[2:10:2] {
			b.WriteString(s[g : g+2])
		}
		digits := s[m[2]:m[3]] + s[m[4]:m[5]] + s[m[6]:m[7]] + s[m[8]:m[9]]
		_ = b
		start := m[0]
		if s[start] != digits[0] {
			start++
		}
		end := m[1]
		if end > start && !isDigit(s[end-1]) {
			end--
		}
		if seen[digits] {
			continue
		}
		seen[digits] = true
		out = append(out, NIP{Digits: digits, Span: s[start:end], Start: start, Valid: ValidNIP(digits)})
	}
	return out
}

// FormatNIP writes digits in the grouped form 109-000-72-29.
func FormatNIP(digits string) string {
	if len(digits) != 10 {
		return digits
	}
	return digits[0:3] + "-" + digits[3:6] + "-" + digits[6:8] + "-" + digits[8:10]
}

func isDigit(b byte) bool { return b >= '0' && b <= '9' }
