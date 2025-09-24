import { describe, it, expect, beforeEach } from 'vitest'
import { Clarinet, Tx, Chain, Account, types } from '@hirosystems/clarinet-js'

describe('AI-Powered Payment Risk Assessment Tests', () => {
  let chain
  let accounts
  let deployer
  let user1
  let user2

  beforeEach(() => {
    chain = new Chain()
    accounts = chain.accounts
    deployer = accounts.get('deployer')
    user1 = accounts.get('wallet_1')
    user2 = accounts.get('wallet_2')
  })

  describe('Contract Initialization', () => {
    it('should initialize with correct risk thresholds', () => {
      const getRiskThresholds = chain.callReadOnlyFn(
        'ai-payment-risk',
        'get-risk-thresholds',
        [],
        deployer.address
      )
      
      expect(getRiskThresholds.result).toEqual(
        types.tuple({
          low: types.uint(30),
          high: types.uint(70)
        })
      )
    })

    it('should have default risk factors configured', () => {
      const getVelocityFactor = chain.callReadOnlyFn(
        'ai-payment-risk',
        'get-risk-factor',
        [types.ascii('velocity')],
        deployer.address
      )
      
      expect(getVelocityFactor.result).toEqual(
        types.some(
          types.tuple({
            weight: types.uint(25),
            enabled: types.bool(true),
            threshold: types.uint(5)
          })
        )
      )
    })
  })

  describe('User Balance Management', () => {
    it('should allow users to deposit funds', () => {
      const block = chain.mineBlock([
        Tx.contractCall(
          'ai-payment-risk',
          'deposit',
          [types.uint(1000)],
          user1.address
        )
      ])

      expect(block.receipts[0].result).toEqual(types.ok(types.uint(1000)))
      
      const balance = chain.callReadOnlyFn(
        'ai-payment-risk',
        'get-user-balance',
        [types.principal(user1.address)],
        deployer.address
      )
      
      expect(balance.result).toEqual(types.uint(1000))
    })

    it('should reject zero amount deposits', () => {
      const block = chain.mineBlock([
        Tx.contractCall(
          'ai-payment-risk',
          'deposit',
          [types.uint(0)],
          user1.address
        )
      ])

      expect(block.receipts[0].result).toEqual(types.err(types.uint(102))) // ERR-INVALID-AMOUNT
    })
  })

  describe('Risk Assessment', () => {
    beforeEach(() => {
      // Setup user with some funds
      chain.mineBlock([
        Tx.contractCall(
          'ai-payment-risk',
          'deposit',
          [types.uint(1000)],
          user1.address
        )
      ])
    })

    it('should assess payment risk for new user (low risk)', () => {
      const block = chain.mineBlock([
        Tx.contractCall(
          'ai-payment-risk',
          'assess-payment-risk',
          [types.principal(user2.address), types.uint(100)],
          user1.address
        )
      ])

      expect(block.receipts[0].result.expectOk()).toBeTruthy()
      
      const result = block.receipts[0].result.expectOk()
      expect(result['payment-id']).toEqual(types.uint(1))
      expect(result['risk-level']).toEqual(types.uint(1)) // RISK-LOW
    })

    it('should get AI assessment without creating payment request', () => {
      const assessment = chain.callReadOnlyFn(
        'ai-payment-risk',
        'get-ai-assessment',
        [types.principal(user1.address), types.uint(100)],
        deployer.address
      )
      
      expect(assessment.result).toBeTruthy()
      const result = assessment.result
      expect(result['risk-level']).toEqual(types.uint(1)) // Should be low risk for new user
    })

    it('should reject invalid payment amounts', () => {
      const block = chain.mineBlock([
        Tx.contractCall(
          'ai-payment-risk',
          'assess-payment-risk',
          [types.principal(user2.address), types.uint(0)],
          user1.address
        )
      ])

      expect(block.receipts[0].result).toEqual(types.err(types.uint(102))) // ERR-INVALID-AMOUNT
    })
  })

  describe('Payment Execution', () => {
    beforeEach(() => {
      // Setup users with funds and assess a payment
      chain.mineBlock([
        Tx.contractCall(
          'ai-payment-risk',
          'deposit',
          [types.uint(1000)],
          user1.address
        ),
        Tx.contractCall(
          'ai-payment-risk',
          'assess-payment-risk',
          [types.principal(user2.address), types.uint(100)],
          user1.address
        )
      ])
    })

    it('should execute low-risk payments successfully', () => {
      const block = chain.mineBlock([
        Tx.contractCall(
          'ai-payment-risk',
          'execute-payment',
          [types.uint(1)],
          user1.address
        )
      ])

      expect(block.receipts[0].result.expectOk()).toBeTruthy()
      
      // Check balances updated correctly
      const senderBalance = chain.callReadOnlyFn(
        'ai-payment-risk',
        'get-user-balance',
        [types.principal(user1.address)],
        deployer.address
      )
      
      const recipientBalance = chain.callReadOnlyFn(
        'ai-payment-risk',
        'get-user-balance',
        [types.principal(user2.address)],
        deployer.address
      )
      
      expect(senderBalance.result).toEqual(types.uint(900))
      expect(recipientBalance.result).toEqual(types.uint(100))
    })

    it('should reject payment execution by non-sender', () => {
      const block = chain.mineBlock([
        Tx.contractCall(
          'ai-payment-risk',
          'execute-payment',
          [types.uint(1)],
          user2.address // Wrong user trying to execute
        )
      ])

      expect(block.receipts[0].result).toEqual(types.err(types.uint(100))) // ERR-OWNER-ONLY
    })

    it('should reject payment with insufficient balance', () => {
      // Assess a large payment that exceeds balance
      chain.mineBlock([
        Tx.contractCall(
          'ai-payment-risk',
          'assess-payment-risk',
          [types.principal(user2.address), types.uint(2000)],
          user1.address
        )
      ])

      const block = chain.mineBlock([
        Tx.contractCall(
          'ai-payment-risk',
          'execute-payment',
          [types.uint(2)],
          user1.address
        )
      ])

      expect(block.receipts[0].result).toEqual(types.err(types.uint(105))) // ERR-INSUFFICIENT-BALANCE
    })
  })

  describe('Admin Functions', () => {
    it('should allow owner to update risk thresholds', () => {
      const block = chain.mineBlock([
        Tx.contractCall(
          'ai-payment-risk',
          'set-risk-thresholds',
          [types.uint(20), types.uint(80)],
          deployer.address
        )
      ])

      expect(block.receipts[0].result).toEqual(types.ok(types.bool(true)))
      
      const newThresholds = chain.callReadOnlyFn(
        'ai-payment-risk',
        'get-risk-thresholds',
        [],
        deployer.address
      )
      
      expect(newThresholds.result).toEqual(
        types.tuple({
          low: types.uint(20),
          high: types.uint(80)
        })
      )
    })

    it('should reject threshold updates from non-owner', () => {
      const block = chain.mineBlock([
        Tx.contractCall(
          'ai-payment-risk',
          'set-risk-thresholds',
          [types.uint(20), types.uint(80)],
          user1.address
        )
      ])

      expect(block.receipts[0].result).toEqual(types.err(types.uint(100))) // ERR-OWNER-ONLY
    })

    it('should allow owner to blacklist users', () => {
      const block = chain.mineBlock([
        Tx.contractCall(
          'ai-payment-risk',
          'add-to-blacklist',
          [types.principal(user1.address)],
          deployer.address
        )
      ])

      expect(block.receipts[0].result).toEqual(types.ok(types.bool(true)))
      
      const isBlacklisted = chain.callReadOnlyFn(
        'ai-payment-risk',
        'is-blacklisted',
        [types.principal(user1.address)],
        deployer.address
      )
      
      expect(isBlacklisted.result).toEqual(types.bool(true))
    })

    it('should allow owner to verify users', () => {
      const block = chain.mineBlock([
        Tx.contractCall(
          'ai-payment-risk',
          'verify-user',
          [types.principal(user1.address)],
          deployer.address
        )
      ])

      expect(block.receipts[0].result).toEqual(types.ok(types.bool(true)))
      
      const profile = chain.callReadOnlyFn(
        'ai-payment-risk',
        'get-user-profile',
        [types.principal(user1.address)],
        deployer.address
      )
      
      expect(profile.result.expectSome()['is-verified']).toEqual(types.bool(true))
      expect(profile.result.expectSome()['reputation-score']).toEqual(types.uint(80))
    })
  })

  describe('User Profile Tracking', () => {
    it('should update user profile after successful payment', () => {
      // Setup and execute a payment
      chain.mineBlock([
        Tx.contractCall('ai-payment-risk', 'deposit', [types.uint(1000)], user1.address),
        Tx.contractCall('ai-payment-risk', 'assess-payment-risk', 
                       [types.principal(user2.address), types.uint(100)], user1.address),
        Tx.contractCall('ai-payment-risk', 'execute-payment', [types.uint(1)], user1.address)
      ])

      const senderProfile = chain.callReadOnlyFn(
        'ai-payment-risk',
        'get-user-profile',
        [types.principal(user1.address)],
        deployer.address
      )
      
      const profile = senderProfile.result.expectSome()
      expect(profile['total-transactions']).toEqual(types.uint(1))
      expect(profile['successful-transactions']).toEqual(types.uint(1))
      expect(profile['total-volume']).toEqual(types.uint(100))
    })
  })
})