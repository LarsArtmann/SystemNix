// Package facts holds the seven answers a commercial document gives, each
// with how well it is established.
//
// The distinction that matters is between an answer that is merely the best
// guess (Accepted) and one that a second, independent check agrees with
// (Verified): a document whose facts are all Verified or NotStated needs no
// person, everything else goes to review with a reason.
package facts

import (
	"fmt"
	"strings"
	"time"
)

// Status says how well a value is established.
type Status string

const (
	// Verified: two independent sources agree, or an intrinsic check passed
	// (a checksum, the sum of the line items).
	Verified Status = "verified"
	// Accepted: one source above its threshold and nothing contradicts it.
	Accepted Status = "accepted"
	// Conflict: sources above their thresholds disagree. Value holds the
	// stronger source, Note the disagreement.
	Conflict Status = "conflict"
	// Unresolved: nothing above a threshold. Value is the zero value.
	Unresolved Status = "unresolved"
	// NotStated: the document does not carry the fact, legitimately.
	NotStated Status = "not_stated"
)

// Confidence is the probability that Value is right, from the weakest
// supporting source. It is not a substitute for Status: an Accepted 0.95 is
// still one source's word.
type Confidence = float64

// Fact is one answer with its standing.
type Fact[T any] struct {
	Value      T          `json:"value"`
	Status     Status     `json:"status"`
	Confidence Confidence `json:"confidence"`
	Evidence   []string   `json:"evidence,omitempty"`
	Source     string     `json:"source,omitempty"`
	Note       string     `json:"note,omitempty"`
}

// New builds a fact. Evidence strings are verbatim spans or source labels.
func New[T any](value T, status Status, confidence Confidence, source string, evidence ...string) Fact[T] {
	return Fact[T]{Value: value, Status: status, Confidence: confidence, Source: source, Evidence: evidence}
}

// Missing is a fact the document legitimately does not carry.
func Missing[T any](source, note string) Fact[T] {
	var zero T
	return Fact[T]{Value: zero, Status: NotStated, Confidence: 1, Source: source, Note: note}
}

// Unknown is a fact no source settled.
func Unknown[T any](source, note string, evidence ...string) Fact[T] {
	var zero T
	return Fact[T]{Value: zero, Status: Unresolved, Source: source, Note: note, Evidence: evidence}
}

// NeedsReview reports whether a person must settle this fact.
func (f Fact[T]) NeedsReview() bool {
	return f.Status == Unresolved || f.Status == Conflict
}

// Kind is what the document is. The question "invoice or receipt" has a third
// answer on a real archive: most documents are neither.
type Kind string

const (
	KindInvoice   Kind = "invoice"
	KindReceipt   Kind = "receipt"
	KindStatement Kind = "bank_statement"
	KindContract  Kind = "contract"
	KindOther     Kind = "other"
)

// Party is a company or person on a document. TaxID is its tax number as
// printed, without the country prefix.
type Party struct {
	Name  string `json:"name"`
	TaxID string `json:"tax_id,omitempty"`
}

// IsZero reports whether the party is empty.
func (p Party) IsZero() bool { return p.Name == "" && p.TaxID == "" }

func (p Party) String() string {
	if p.TaxID == "" {
		return p.Name
	}
	return p.Name + " (" + p.TaxID + ")"
}

// Money is an amount in minor units (cents) with its currency code. An empty
// currency means the document did not say.
type Money struct {
	Amount   int64  `json:"amount"`
	Currency string `json:"currency"`
}

// IsZero reports whether the amount is absent.
func (m Money) IsZero() bool { return m == Money{} }

func (m Money) String() string {
	sign := ""
	cents := m.Amount
	if cents < 0 {
		sign, cents = "-", -cents
	}
	return fmt.Sprintf("%s%d.%02d %s", sign, cents/100, cents%100, m.Currency)
}

// Range is a period from one day to another, both inclusive. A single day
// has From == To.
type Range struct {
	From time.Time `json:"from"`
	To   time.Time `json:"to"`
}

// IsValid reports whether the range is set and ordered.
func (r Range) IsValid() bool {
	return !r.From.IsZero() && !r.To.IsZero() && !r.To.Before(r.From)
}

// LineItem is one position of an invoice or receipt.
type LineItem struct {
	Name      string `json:"name"`
	Quantity  string `json:"quantity,omitempty"`
	UnitPrice *Money `json:"unit_price,omitempty"`
	VATRate   string `json:"vat_rate,omitempty"`
	Net       *Money `json:"net,omitempty"`
	VAT       *Money `json:"vat,omitempty"`
	Gross     *Money `json:"gross,omitempty"`
	Evidence  string `json:"evidence,omitempty"`
}

// Totals is the arithmetic check of the line items against the document.
type Totals struct {
	Net        *Money `json:"net,omitempty"`
	VAT        *Money `json:"vat,omitempty"`
	Gross      *Money `json:"gross,omitempty"`
	LinesNet   int64  `json:"lines_net"`
	LinesVAT   int64  `json:"lines_vat"`
	LinesGross int64  `json:"lines_gross"`
	// Checked is false when no document total was found; the sums are then
	// the only thing known and prove nothing.
	Checked     bool `json:"checked"`
	Consistent  bool `json:"consistent"`
	LinesDropped int  `json:"lines_dropped"`
}

// Document is the complete result for one document.
type Document struct {
	DocumentID int                `json:"document_id"`
	Title      string             `json:"title"`
	Kind       Fact[Kind]         `json:"kind"`
	Buyer      Fact[Party]        `json:"buyer"`
	Seller     Fact[Party]        `json:"seller"`
	SellerNIP  Fact[string]       `json:"seller_nip"`
	IssuedOn   Fact[time.Time]    `json:"issued_on"`
	Period     Fact[Range]        `json:"period"`
	LineItems  Fact[[]LineItem]  `json:"line_items"`
	Totals     Totals             `json:"totals"`
}

// Answers names the facts in the order the owner asked for them.
func (d Document) Answers() []namedFact {
	return []namedFact{
		{"1 invoice or receipt", d.Kind.NeedsReview(), d.Kind.Status},
		{"2 for (buyer)", d.Buyer.NeedsReview(), d.Buyer.Status},
		{"3 from (seller)", d.Seller.NeedsReview(), d.Seller.Status},
		{"4 seller NIP", d.SellerNIP.NeedsReview(), d.SellerNIP.Status},
		{"5 issued on", d.IssuedOn.NeedsReview(), d.IssuedOn.Status},
		{"6 period", d.Period.NeedsReview(), d.Period.Status},
		{"7 line items", d.LineItems.NeedsReview(), d.LineItems.Status},
	}
}

type namedFact struct {
	Question string
	Review   bool
	Status   Status
}

// Review lists the questions a person must settle. An empty list means every
// answer is established or legitimately absent.
func (d Document) Review() []string {
	var reasons []string
	for _, a := range d.Answers() {
		if a.Review {
			reasons = append(reasons, fmt.Sprintf("%s: %s", a.Question, a.Status))
		}
	}
	return reasons
}

// Settled reports whether no answer needs a person.
func (d Document) Settled() bool { return len(d.Review()) == 0 }

// Summary is one line per document for the table output.
func (d Document) Summary() string {
	parts := []string{fmt.Sprintf("#%d %s", d.DocumentID, d.Kind.Value)}
	parts = append(parts, "buyer="+d.Buyer.Value.Name, "seller="+d.Seller.Value.Name)
	if d.SellerNIP.Value != "" {
		parts = append(parts, "nip="+d.SellerNIP.Value)
	}
	if !d.IssuedOn.Value.IsZero() {
		parts = append(parts, "issued="+d.IssuedOn.Value.Format("2006-01-02"))
	}
	if d.Period.Value.IsValid() {
		parts = append(parts, "period="+d.Period.Value.From.Format("2006-01-02")+".."+d.Period.Value.To.Format("2006-01-02"))
	}
	parts = append(parts, fmt.Sprintf("items=%d", len(d.LineItems.Value)))
	if reasons := d.Review(); len(reasons) > 0 {
		parts = append(parts, "REVIEW("+strings.Join(reasons, "; ")+")")
	}
	return strings.Join(parts, " | ")
}
