# Mashwar (مشوار)

**A smart transportation platform that connects passengers with drivers in Palestine.**

Graduation Project

## Overview

Mashwar is a ride-hailing platform designed for Palestine. Passengers request rides with a clear, fixed fare shown before confirmation. Drivers are matched fairly based on availability, distance, and vehicle type. Both sides get live tracking, ratings, and notifications, and administrators get tools to manage users, rides, and reports.

## Team

| Member | Role | Features |
|---|---|---|
| Sama Alaa Salahat | Team Leader | Driver Matching, Ride Acceptance, Ride Status, Live GPS Tracking & Trip Sharing, Ride History, Route Algorithm, Reports & Summaries |
| Aya Hindi | Team Member | Sign Up / Login, User Roles, Ratings & Reviews, Notifications, Admin Dashboard, Profit for the Company and Institutions, AI Assistant |
| Toleen | Team Member | User Profile, Child Safety, Pickup & Destination, Ride Booking & Fixed Fare, Payment, Vehicle Type Selection, Parcel Delivery |

**Supervisor:** Dr. Mohammad Hussein

## Features

| # | Feature | # | Feature |
|---|---|---|---|
| 1 | Sign Up / Login | 12 | Ride History |
| 2 | User Roles | 13 | Ratings & Reviews |
| 3 | User Profile | 14 | Notifications |
| 4 | Child Safety | 15 | Admin Dashboard |
| 5 | Pickup & Destination | 16 | Route Algorithm |
| 6 | Ride Booking & Fixed Fare | 17 | Vehicle Type Selection |
| 7 | Payment | 18 | Profit for the Company and Institutions |
| 8 | Driver Matching | 19 | Reports & Summaries |
| 9 | Ride Acceptance | 20 | Parcel Delivery |
| 10 | Ride Status | 21 | AI Assistant |
| 11 | Live GPS Tracking & Trip Sharing | | |

## Project Phases

| Phase | Goal |
|---|---|
| 1. Planning & Requirements | Scope, SRS, use cases, user stories, acceptance criteria |
| 2. Design | ERD, API contract, UI/UX, architecture |
| 3. MVP Development | Working end-to-end ride flow |
| 4. Advanced Features | Remaining prioritized features |
| 5. Testing & Integration | End-to-end testing and stabilization |
| 6. Final Documentation | Final report, demo, presentation |

**Current phase:** Phase 1, Planning & Requirements.

## Technology (planned)

The final stack will be confirmed in the Design phase.

- Mobile app: Flutter
- Backend and database: to be decided
- Maps and routing: to be decided

## Repository Structure

```
mishwar/
├── README.md
└── docs/
    ├── 00-planning/        Project plan, scope, risk register
    ├── 01-features/        One file per feature (SF-01 ... SF-21)
    ├── 02-requirements/    Non-functional requirements, stakeholder analysis
    ├── 03-use-cases/       Use case diagram and specifications
    ├── 04-user-stories/    User stories and acceptance criteria
    ├── 05-design/          ERD, API contract, wireframes
    ├── templates/          Feature template
    └── meeting-minutes/    Weekly meeting notes
```

## Team Workflow

- **Tasks:** GitHub Issues and the project board. Each feature is a parent issue with sub-issues. One issue has one owner.
- **Branches:** one branch per task, for example `docs/sf-08-driver-matching`.
- **Reviews:** every pull request needs a review from another member before merging to `main`.
- **Definition of Done:** written, reviewed, and merged.
- **Meetings:** weekly team meeting, with minutes saved in `docs/meeting-minutes/`.

## Status

- [x] Repository created
- [x] Feature issues opened
- [ ] Project plan and scope approved by the supervisor
- [ ] SRS completed
- [ ] Design completed
- [ ] MVP completed
