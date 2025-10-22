
GreenPay is a simple Clarity smart contract that rewards eco‑friendly actions with on‑chain Green Points. Users submit actions (e.g., recycling, biking, public transit), verifiers approve them, and points are minted to the user’s wallet. Users can later redeem points for badges or vouchers registered by the contract admin.

This project avoids cross‑contract calls and traits. It uses a single Clarity contract with clean, minimal logic.

## Core concepts
- Users: principals that can submit eco actions and hold point balances.
- Verifiers: allow‑listed principals who can approve submitted actions.
- Admin: contract deployer; manages action types, verifiers, and redeemable items.
- Action types: predefined categories of eco actions with their point values.
- Actions: user‑submitted entries that must be approved by a verifier to mint points.
- Points: a simple internal ledger (not SIP‑010) with mint/burn on approval/redeem.

## Features
- Register and manage action types with fixed point awards.
- Submit eco actions referencing a known action type.
- Verifier approval flow to prevent abuse; awards points once approved.
- View balances, action history, and item catalogs.
- Redeem points for registered items (badges/vouchers) that burn points.
- Pausable by admin in emergencies.

## Repository structure
- contracts/green-pay.clar — main contract implementation
- Clarinet.toml — Clarinet configuration
- package.json — project scripts
- docs/ — PR title/description and commit message templates

## Development
Requirements: Clarinet installed.

Useful commands:
- Install deps: `npm install`
- Create a contract: `clarinet contract new green-pay`
- Typecheck and lint Clarity: `clarinet check`

## Testing locally
- Run syntax/type checks:
  - `clarinet check`

## Security model and assumptions
- Admin is trusted to set fair point values and verifier lists.
- Verifiers are trusted to validate real‑world actions off‑chain before approving.
- No external calls; state is confined to this contract.

## License
MIT