Feature: Invite friends to a multiplayer party
  A party game needs at least 3 players: the host and two friends who accept.
  Friends who decline, don't answer in time or leave don't stop the others
  from playing, as long as 3 players can still be reached.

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
    And Petros cannot start the game yet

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

  Scenario: The party is cancelled when 3 players can no longer be reached
    Given Petros has invited Giannis and Kostas to a party
    And Kostas has accepted
    When Giannis declines
    Then the party is cancelled
    And Petros and Kostas are told that not enough players accepted

  Scenario: A friend who leaves before the start frees their place
    Given Petros has invited Giannis, Kostas and Maria to a party
    And Giannis and Kostas have accepted
    When Kostas leaves the party
    Then Petros sees that Kostas left
    And the party waits for Maria

  Scenario: The host cancels the party
    Given Petros has invited Giannis, Kostas and Maria to a party
    And Kostas has accepted
    And Giannis has the invitation open
    When Petros cancels the party
    Then Kostas returns to the home screen and is told that Petros cancelled the party
    And Giannis's invitation closes, telling them that Petros cancelled the party
    And Maria can no longer accept the invitation
