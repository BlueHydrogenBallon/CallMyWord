Feature: Invite friends to a multiplayer party
  A party is for the host and at least two invited friends. When a friend
  declines, doesn't answer in time or leaves, everyone in the party sees it,
  and the host has 15 seconds to choose between playing with the rest, even if
  only one friend is left, and returning everyone to the home screen.

  Background:
    Given Petros, Giannis, Kostas and Maria are friends and online

  Scenario: Petros needs to invite at least two friends
    When Petros selects only Giannis for a party
    Then Petros cannot create the party
    When Petros also selects Kostas
    Then Petros can create the party

  Scenario: Petros sees each friend's answer
    Given Petros has invited Giannis, Kostas and Maria to a party
    When Giannis declines
    And Kostas accepts
    Then Petros sees that Giannis declined
    And Petros sees that Kostas accepted
    And Petros sees that Maria has not answered yet

  Scenario: The party goes on without a friend who declines
    Given Petros has invited Giannis, Kostas and Maria to a party
    When Giannis declines
    And Kostas and Maria accept
    Then Petros can start a game for 3 players
    And Giannis is not in the game

  Scenario: A friend who does not answer in time counts as declining
    Given Petros has invited Giannis, Kostas and Maria to a party
    And Kostas and Maria have accepted
    When Giannis's 5 minutes to answer run out
    Then Petros sees that Giannis didn't answer in time
    And Petros can still start a game for 3 players

  Scenario: Petros can start before everyone has answered
    Given Petros has invited Giannis, Kostas and Maria to a party
    And Kostas and Maria have accepted
    When Petros starts the game
    Then the game starts with Petros, Kostas and Maria
    And Giannis's invitation is no longer open

  Scenario: Petros plays with the rest after a friend declines
    Given Petros has invited Giannis and Kostas to a party
    And Kostas has accepted
    When Giannis declines
    Then Petros and Kostas see that Giannis declined
    And Petros can choose to play with the rest or return to the home screen
    And a 15 second countdown is next to the button to return to the home screen
    When Petros chooses to play with the rest
    Then the game starts with Petros and Kostas

  Scenario: Petros continues while a friend has not answered yet
    Given Petros has invited Giannis, Kostas and Maria to a party
    And Kostas has accepted
    When Giannis declines
    And Petros chooses to continue with the rest
    Then the countdown stops
    And the party waits for Maria
    And Petros can start the game without waiting for Maria

  Scenario: Petros returns everyone to the home screen after a decline
    Given Petros has invited Giannis and Kostas to a party
    And Kostas has accepted
    And Giannis has declined
    When Petros chooses to return to the home screen
    Then Petros and Kostas return to the home screen

  Scenario: Petros does not choose in time after a decline
    Given Petros has invited Giannis and Kostas to a party
    And Kostas has accepted
    And Giannis has declined
    When the 15 second countdown reaches zero
    Then Petros and Kostas return to the home screen
    And they are told that the time to decide ran out

  Scenario: The party is cancelled when every friend has declined
    Given Petros has invited Giannis and Kostas to a party
    When Giannis and Kostas decline
    Then the party is cancelled
    And Petros is told that not enough players accepted

  Scenario: A friend who leaves before the start frees their place
    Given Petros has invited Giannis, Kostas and Maria to a party
    And Giannis and Kostas have accepted
    When Kostas leaves the party
    Then Petros sees that Kostas left
    And Petros can choose to continue with the rest or return to the home screen

  Scenario: The host cancels the party
    Given Petros has invited Giannis, Kostas and Maria to a party
    And Kostas has accepted
    And Giannis has the invitation open
    When Petros cancels the party
    Then Kostas returns to the home screen and is told that Petros cancelled the party
    And Giannis's invitation closes, telling them that Petros cancelled the party
    And Maria can no longer accept the invitation
